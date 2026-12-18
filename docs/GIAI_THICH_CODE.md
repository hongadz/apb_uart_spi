# Giải thích code RTL

Tài liệu này đi qua từng module trong `rtl/`: module làm gì, các thanh ghi và tín hiệu chính, và những chỗ thời gian cần chú ý. Bit của từng thanh ghi xem tại [register_map.md](register_map.md). Khung SPI xem tại [spi_protocol.md](spi_protocol.md).

Code ứng với commit `6e83172`, lần sửa RTL gần nhất (đặc tả APB-UART 1.2).

## 1. Cây module

```
tt_um_hust_apb_uart            wrapper Tiny Tapeout
├── spi2apb                    SPI slave → APB master
│   ├── sync2 ×3               cs_n, sclk, mosi
│   ├── spi2apb_ctrl           FSM khung SPI + FSM APB master
│   └── spi2apb_dp
└── apb_uart_core              lõi UART (có thêm cổng trạng thái cho TT)
    ├── apb_slave              APB4, pready = 1
    ├── uart_regs              7 thanh ghi, E1–E5, cờ RX, irq, rts_n
    ├── sync2 ×2               rx, cts_n
    ├── uart_baud_gen          xung tick = 16 × baud
    ├── uart_tx  = uart_tx_ctrl + uart_tx_dp
    └── uart_rx  = uart_rx_ctrl + uart_rx_dp

apb_uart                       module chấm điểm: bọc apb_uart_core, đúng 16 cổng của đặc tả
```

Thứ tự biên dịch (từ lá lên top) nằm trong [sim/filelist.f](../sim/filelist.f).

## 2. Quy ước chung

- **Một clock `pclk`, reset `presetn` không đồng bộ, mức thấp.** Mọi flip-flop viết theo mẫu `always @(posedge clk or negedge rst_n)`, kể cả thanh ghi dữ liệu (đặc tả: `presetn` tác động không đồng bộ).
- **`tick` là xung cho phép, không phải clock.** Nó rộng 1 chu kỳ pclk, lặp 16 lần trong mỗi bit UART. Bộ đếm trong TX và RX chỉ tăng khi `tick = 1`.
- **Phong cách FSMD.**
  - Controller (`*_ctrl`) gồm thanh ghi `state`, khối `always @(*)` tính `state_nx`, và các lệnh `dp_*`. Các lệnh `dp_*` là `assign` tổ hợp (kiểu Mealy) và chỉ rộng 1 chu kỳ.
  - Datapath (`*_dp`) chứa bộ đếm và thanh ghi. Chúng chỉ đổi khi có lệnh `dp_*`, và trả cờ (`samp`, `bit_end`, `last_bit`, …) ngược về controller.
- **Quy tắc viết:** mọi `if` có `else` (kể cả `x <= x`), mọi `case` có `default`, mỗi `always @(*)` gán một tín hiệu, không có latch. Kiểm latch nằm trong [syn/synth.ys](../syn/synth.ys).
- **Đầu vào không đồng bộ qua `sync2`.** Gồm `rx`, `cts_n`, `spi_*`. Tín hiệu đồng bộ ra muộn 2 chu kỳ pclk, đặt tên đuôi `_s` (`rx_s`, `cts_s`, …).
- **Ưu tiên trong mỗi thanh ghi** đi từ trên xuống: `rst_n` → `srst` (soft reset) → lệnh → giữ nguyên.

## 3. `apb_slave`

[rtl/apb_slave.v](../rtl/apb_slave.v) không có FSM vì `pready = 1`, nên pha ACCESS chính là `psel & penable`.

```verilog
wr_en   = psel & penable &  pwrite;
rd_en   = psel & penable & ~pwrite;
pslverr = (wr_en | rd_en) & reg_err;   // reg_err do uart_regs tính
prdata  = rd_en ? reg_rdata : 0;
```

Mọi thứ ở đây là tổ hợp. Lệnh ghi có hiệu lực ở sườn lên pclk cuối pha ACCESS.

## 4. `uart_regs`: thanh ghi, lỗi, cờ

[rtl/uart_regs.v](../rtl/uart_regs.v) là khối lớn nhất của lõi.

### 4.1 Giải mã địa chỉ

```verilog
idx     = addr[4:2];
addr_ok = addr[11:5] == 0 && addr[1:0] == 0 && idx != 7;
```
Các tín hiệu chọn `sel_tx`, `sel_rx`, `sel_cfg`, `sel_ctrl`, `sel_stat`, `sel_baud`, `sel_ier` tương ứng `idx` = 0…6.

### 4.2 `pslverr` E1–E5

| Mã | Biểu thức | Ý nghĩa |
|----|-----------|---------|
| E1 | `access & ~addr_ok` | địa chỉ sai |
| E2 | `wr_en & (sel_rx \| sel_stat)` | ghi vào thanh ghi chỉ đọc |
| E3 | `wr_en & ~tx_done & ((sel_tx & strb[0]) \| (sel_ctrl & ctrl_start & ~ctrl_srst))` | ghi TXDATA (byte 0) hoặc `start_tx` khi đang phát |
| E4 | `wr_en & (~tx_done \| rx_busy) & ((sel_cfg & strb[0]) \| (sel_baud & baud_lanes))` | đổi CFG hoặc BAUD khi TX hay RX đang bận |
| E5 | `wr_en & sel_baud & (div_int_new == 0)` | `div_int` mới bằng 0 |

`div_int_new` ghép từ các byte được `pstrb` cho phép ghi với các byte cũ, nên E5 xét đúng giá trị **sau** khi ghi.

`wr_ok = wr_en & ~reg_err`: một lệnh ghi lỗi không làm đổi thanh ghi nào.

### 4.3 Lệnh ra lõi UART

| Tín hiệu | Điều kiện |
|----------|-----------|
| `tx_start` | `wr_ok & sel_ctrl & ctrl_start & ~ctrl_srst & ~tx_dis` |
| `srst` | flip-flop: lên 1 trong **1 chu kỳ ngay sau** lệnh ghi CTRL có `soft_rst = 1` |
| `baud_clr` | `srst`, hoặc ghi BAUD thành công. Khi đó `uart_baud_gen` đếm lại từ đầu |

Trong chu kỳ `srst = 1`, mọi thanh ghi về giá trị reset (TXDATA, CFG, IER, BAUD, RXDATA, các cờ), và TX, RX về IDLE.

### 4.4 RXDATA và các cờ RX

```verilog
rd_rx  = rd_en & sel_rx;
rx_new = rx_valid & ~(rx_done & ~rd_rx);   // nhận ký tự mới
rx_ovr = rx_valid &  rx_done & ~rd_rx;     // tràn: giữ RXDATA cũ
```
- Khung mới về khi `rx_done = 0`, **hoặc** đúng chu kỳ phần mềm đang đọc RXDATA: lưu vào `rx_data`, bật `rx_done`, chép `parity_err` và `frame_err` của khung đó.
- Khung mới về khi `rx_done = 1` và không có lệnh đọc: `overrun = 1`, `rx_data` giữ ký tự cũ.
- Đọc RXDATA xoá `rx_done`, `parity_err`, `frame_err`, `overrun`. Nếu cùng chu kỳ có ký tự mới thì ký tự mới thắng.

### 4.5 `irq` và `rts_n`

```verilog
irq_q <= (ier[0] & tx_done) | (ier[1] & rx_done) | (ier[2] & (parity_err | frame_err | overrun));

rts_n_q <= srst_req | srst;                 // reset: rts_n_q = 1
assign rts_n = rts_n_q | rx_dis | rx_done;
```
- `irq` là tín hiệu mức, lấy từ flip-flop nên trễ 1 chu kỳ.
- `rts_n` = 1 trong 3 trường hợp:
  - khi đang reset và ở chu kỳ đầu sau reset;
  - trong 2 chu kỳ quanh soft reset (chu kỳ `srst` và chu kỳ sau đó);
  - khi `rx_dis | rx_done`.

  Phần `rx_dis | rx_done` là tổ hợp nên `rts_n` khớp với STAT **trong cùng chu kỳ**. Assertion `ap_rts_eq` của testbench kiểm đúng điều này.

### 4.6 Đọc

`rdata` là mux tổ hợp theo `idx`. CTRL đọc về 0. STAT có thứ tự bit:
```
{overrun, frame_err, rx_dis, tx_dis, rx_busy, parity_err, rx_done, tx_done}
```

## 5. `uart_baud_gen`: bộ chia phân số

[rtl/uart_baud_gen.v](../rtl/uart_baud_gen.v): `D = div_int + div_frac/16`, `baud = f_pclk / (16·D)`.

- `acc` (4 bit) cộng dồn phần lẻ `div_frac`. `sum = acc + div_frac`; nếu `sum ≥ 16` (carry) thì chu kỳ tick hiện tại dài `L = div_int + 1`, ngược lại `L = div_int`.
- Bộ đếm lùi: ở chu kỳ thứ j (0 … L − 1) của một chu kỳ tick, `cur = div_int − j`. Chu kỳ đầu (`first = 1`, sau reset, `clr` hoặc tick) lấy thẳng `cur = div_int`; các chu kỳ sau lấy `cur = rem`, với `rem <= cur − 1` ở mỗi chu kỳ.
- Chu kỳ cuối j = L − 1 tương đương `cur = 1 − carry`, nên `hit = (cur[11:1] == 0) & (cur[0] == ~carry)`: chỉ dò 0 trên 11 bit, không cần bộ cộng `div_int + carry − 1` và bộ so sánh `>=`. `rem` reset về 0, nhưng giá trị của nó không được dùng ở chu kỳ đầu vì `first = 1` lấy thẳng `div_int`.
- `div_int`, `div_frac` chỉ đổi cùng chu kỳ với `clr`, và `div_int = 0` bị E5 chặn, nên `L` không đổi trong một chu kỳ tick.
- Cứ 16 tick liên tiếp thì tổng thời gian đúng bằng `16·div_int + div_frac = 16·D` chu kỳ pclk, tức đúng 1 bit, không tích sai số.
- Ví dụ giá trị reset `0x900D`: D = 13 + 9/16. Một bit dài 217 chu kỳ pclk, khoảng 115 200 baud ở 25 MHz.
- `clr` (lấy từ `baud_clr`) đặt `first = 1` và xoá `acc`. Vì vậy **sau khi ghi BAUD, tick đầu tiên chỉ tới sau khoảng `div_int` chu kỳ.** Điều này ảnh hưởng tới RX (xem 7.3).

## 6. Bộ phát `uart_tx`

### 6.1 FSM ([rtl/uart_tx_ctrl.v](../rtl/uart_tx_ctrl.v))

```
IDLE ─start→ WAIT ─tick & cts_s=0→ START ─bit_end→ DATA ─bit_end & last_bit→ [PAR] → STOP1 → [STOP2] → IDLE
```
- `WAIT`: chờ `cts_n = 0`, và chỉ xét lúc có tick. `cts_n` chỉ được xét **trước** start bit. Khi khung đã bắt đầu thì phát hết, không dừng giữa chừng.
- `srst` đưa FSM về IDLE ngay lập tức.

### 6.2 Lệnh và datapath ([rtl/uart_tx_dp.v](../rtl/uart_tx_dp.v))

| Lệnh | Khi nào | Datapath làm gì |
|------|---------|-----------------|
| `dp_load` | IDLE & start | `tx_done ← 0` |
| `dp_start` | WAIT & tick & ~cts_s | `tick_cnt ← 0`, `tx ← 0` (start bit) |
| `dp_first` | START & bit_end | `bit_cnt ← 0`, `tx ← data[0]` |
| `dp_next` | DATA & bit_end & ~last_bit | `bit_cnt++`, `tx ← data[bit_cnt + 1]` |
| `dp_par` | DATA kết thúc, có parity | `tx ← par ^ ~parity_type` (chẵn: `par`, lẻ: `~par`), `par = ^(data & mask)` |
| `dp_stop` | hết DATA (không parity) hoặc hết PAR | `tx ← 1` |
| `dp_done` | `bit_end` ở stop bit cuối | `tx_done ← 1` |

- Không có thanh ghi dịch: TXDATA và CFG không đổi khi `tx_done = 0` (E3, E4 chặn lệnh ghi, soft reset huỷ khung), nên bit dữ liệu chọn thẳng từ `data[bit_cnt]` và parity tính tổ hợp.
- `mask` che các bit cao theo `data_bits` (5–8 bit), chỉ dùng cho parity.
- `bit_end = tick & tick_cnt == 15`: mỗi bit dài đúng 16 tick.
- `last_bit = bit_cnt == data_bits + 4`, tức bit thứ N−1.
- `tx` và `tx_done` lấy thẳng từ flip-flop nên không có glitch ra pad.

## 7. Bộ thu `uart_rx`

### 7.1 FSM ([rtl/uart_rx_ctrl.v](../rtl/uart_rx_ctrl.v))

```
IDLE ─tick & rx_s=0 & armed→ START ─┬─samp & rx_s=1→ IDLE        (start giả)
                                    └─bit_end→ DATA ─bit_end & last_bit→ [PAR] → STOP1 ─┬─samp & 1 stop→ IDLE
                                                                                        └─bit_end→ STOP2 ─samp→ IDLE
```
- `run = ~srst & rx_en`. Khi `rx_dis = 1` thì FSM về IDLE (`dp_abort`), nhưng **giữ nguyên** kết quả khung trước (RXDATA và các cờ trong `uart_regs`). Chỉ soft reset mới xoá chúng.
- Bộ thu về IDLE **ngay ở giữa stop bit cuối**, không đếm nửa sau. Nhờ vậy nó không lỡ start bit của khung kế khi bên phát chạy nhanh hơn một chút (đặc tả mục 6.2). Với khung 2 stop, stop bit thứ nhất vẫn đếm đủ 16 tick.

### 7.2 Datapath ([rtl/uart_rx_dp.v](../rtl/uart_rx_dp.v))

| Thanh ghi | Vai trò |
|-----------|---------|
| `tick_cnt` | đếm tick trong bit. `samp = tick & tick_cnt == 7` (giữa bit), `bit_end = tick & tick_cnt == 15` |
| `bit_cnt` | chỉ số bit dữ liệu, `last_bit = bit_cnt == data_bits + 4` |
| `par_acc` | XOR các bit dữ liệu đã nhận (xoá khi soft reset, `rx_dis` và ở `dp_accept`) |
| `armed` | đã thấy đường dây = 1 khi ở IDLE. Nếu đường dây bị giữ ở 0 thì không bắt lại start bit liên tục |
| `data` | bit nhận được ghi thẳng vào vị trí `bit_cnt`, các bit `[7:N]` = 0 (xoá khi soft reset và ở `dp_accept`) |
| `perr` | `par_acc ^ rx_s ^ ~parity_type`: chẵn thì XOR mọi bit phải = 0, lẻ thì phải = 1 (xoá khi soft reset và ở `dp_accept`) |
| `ferr` | `ferr \| ~rx_s` ở mỗi stop bit: chỉ cần một stop bit = 0 là lỗi khung (xoá khi soft reset và ở `dp_accept`) |
| `busy` | lên 1 khi start bit hợp lệ (`dp_accept`), về 0 cùng chu kỳ `rx_valid` |
| `rx_valid` | xung 1 chu kỳ khi khung xong, kéo `rx_done` trong `uart_regs` |

### 7.3 Những chỗ thời gian quan trọng

1. **`armed` bật ở mọi chu kỳ pclk, không chờ tick**:
   ```verilog
   assign dp_arm = run & (state == S_IDLE) & rx_s;
   ```
   Ghi BAUD sẽ xoá baud_gen. Nếu `armed` chỉ bật lúc có tick, khung phát ngay sau `uart_setup` có thể đã xuống start bit trước tick đầu tiên. Khi đó start bit bị bỏ qua, và bộ thu bắt nhầm một sườn xuống nằm giữa dữ liệu. Ví dụ: khung 0x96 với stop = 0 bị đọc thành 0xE9.

2. **Tick thấy sườn start được đếm là tick 1** (`dp_cnt_clr` nạp `tick_cnt ← 1`). Bộ thu lấy mẫu ở tick thứ 8 tính từ sườn, nên `rx_done` lên trong cửa sổ `[t_fall + (N − 9/16)·b + T, t_fall + (N − 0.5)·b + 8T]`. Trong đó N là số bit của khung tính tới stop bit cuối, b là thời gian 1 bit, T là chu kỳ pclk.

3. **START kiểm tra lại ở giữa start bit.** Nếu lúc đó `rx_s = 1` thì đó là xung nhiễu ngắn, bộ thu quay về IDLE.

4. **Ở mẫu stop bit cuối, `armed ← rx_s`.** Nếu stop bit = 0 (đường dây vẫn ở 0) thì bộ thu phải chờ đường dây lên 1 lại mới nhận khung tiếp.

## 8. Cầu `spi2apb`

[rtl/spi2apb.v](../rtl/spi2apb.v): SPI mode 0, MSB trước, khung 56 bit. `cs_n`, `sclk`, `mosi` qua `sync2`, nên cần **f_SCLK ≤ f_pclk/10**.

### 8.1 Datapath ([rtl/spi2apb_dp.v](../rtl/spi2apb_dp.v))
- **Phát hiện sườn:** `sclk_rise = sclk_s & ~sclk_d`, `sclk_fall = ~sclk_s & sclk_d`.
- **`bit_cnt`:** số sườn lên đã nhận, về 0 khi `cs_n = 1`.
- **`sr`:** một thanh ghi dịch `DATA_W` bit dùng chung cho MOSI và MISO (dịch trái, MSB ra MISO, MOSI vào LSB). `DATA_W = 32` là cầu đầy đủ; wrapper Tiny Tapeout đặt `DATA_W = 16` vì `uart_regs` chỉ dùng `pwdata[15:0]` và luôn trả `prdata[31:16] = 0`:
  - CMD: dịch byte lệnh vào; ở sườn lên thứ 8 chốt lệnh và xoá `sr`.
  - PAD: giữ; lệnh đọc nạp `prdata[DATA_W-1:0]` khi giao dịch APB xong.
  - DATA: chỉ `DATA_W` bit cuối của pha (bit `48 − DATA_W` … 47) dùng `sr`: sườn xuống phát `sr[DATA_W-1]`, sườn lên dịch MOSI vào; sau đó `sr` là dữ liệu ghi. Các bit DATA trước cửa sổ đó phát MISO = 0 (đúng bằng `prdata[31:DATA_W]`) và bỏ qua MOSI.
  - STAT: giữ, nên `pwdata = sr` ổn định trong giao dịch ghi.
  - Lệnh ghi hoặc lệnh lỗi: `sr = 0` sau byte lệnh nên MISO = 0 ở DATA. `sr` reset về 0 theo `presetn`.
- **`cmd_rw`, `cmd_err`, `paddr[5:2]`:** chốt từ byte lệnh. `cmd_err = 1` khi bit `[6:4]` ≠ 000.
- **`err_q`:** giữ `pslverr` của giao dịch APB để trả về ở bit 55.
- **Bus APB:** `psel`, `penable` là flip-flop; `pwrite = cmd_rw`, `pwdata = sr` (mở rộng 0 lên 32 bit), `pstrb = 4'hF` (cầu chỉ ghi đủ 4 byte; lệnh đọc không dùng `pstrb`).

### 8.2 Controller ([rtl/spi2apb_ctrl.v](../rtl/spi2apb_ctrl.v))
- **Pha khung** suy ra trực tiếp từ `bit_cnt` (bão hoà 56), không có thanh ghi trạng thái riêng: `CMD (bit 0–7) → PAD (8–15) → DATA (16–47) → STAT (48–55) → DONE (56)`. Khi `cs_n = 1`, `bit_cnt` về 0 nên khung về CMD từ bất kỳ pha nào.
- **APB master:** trạng thái chính là `{psel, penable}`: IDLE = 00, SETUP = 10, ACCESS = 11 (chờ pready). `cs_n` **không** huỷ được giao dịch đã phát.
- **Lệnh đọc** (`req_rd`) phát ngay sau sườn lên SCLK thứ 8. Byte PAD cho slave thời gian lấy `prdata` trước khi đẩy ra ở B2–B5.
- **Lệnh ghi** (`req_wr`) phát sau sườn lên thứ 48, khi đã nhận đủ 4 byte dữ liệu.
- **MISO** đổi ở sườn xuống:
  - bit dữ liệu ở DATA;
  - `cmd_err` ở bit 54, `pslverr` ở bit 55;
  - các bit còn lại bằng 0.

`spi_miso = miso_q & ~spi_cs_n`: dùng chân `cs_n` thô để MISO về 0 ngay khi `cs_n` lên, không chờ 2 chu kỳ của bộ đồng bộ.

## 9. Wrapper `tt_um_hust_apb_uart`

[rtl/tt_um_hust_apb_uart.v](../rtl/tt_um_hust_apb_uart.v) nối `spi2apb` vào `apb_uart_core`. Bảng chân nằm trong [README.md](../README.md#pinout-tiny-tapeout). Các chân `uio` không dùng (`uio_oe = 0`).

## 10. Kiểm chứng

Testbench của thầy viết bằng SystemVerilog, không dùng UVM, nằm trong `apb-uart-sinh-vien/public-tests/` với 20 test P và 108 test H đã mã hoá. Makefile tự lấy RTL từ `rtl/` ở gốc repo:

```bash
cd apb-uart-sinh-vien/public-tests
make regress SUITE=public SEEDS="1 7 2026"                  # 20 test P
make regress SUITE=all FILES_F=files_hidden.f SEEDS="1 7"   # 20 P + 108 H, cần Questa ≥ 2025.1
```

| Bộ test | Kết quả |
|---------|---------|
| 20 test P × seed 1, 7, 2026 | **60/60 PASS**, vlog không có warning |
| 39 test D của đội × seed 1, 7, 2026 ([dv/](../dv/README.md)) | **117/117 PASS** |
| 20 test P + 108 test H × seed 1, 7, 2026 | **384/384 PASS** |
| 21 test `plan` × seed 1, 7, 2026 và 2 test `plan_p3` × seed 1 | **65/65 PASS** |
| 25 test `spi` (cầu SPI và wrapper) × seed 1, 7, 2026 | **75/75 PASS** |

Các kết quả trên chạy bằng Questa Altera Starter 2025.2, ngày 16 và 17/12/2026. Chi tiết từng test ở [ket_qua_mo_phong.md](ket_qua_mo_phong.md), độ phủ và cài lỗi ở [do_phu_va_cai_loi.md](do_phu_va_cai_loi.md).

### Lịch sử sửa theo testbench (commit `475fccd`)

| Chỗ sửa | File | Test liên quan |
|---------|------|----------------|
| `armed` không chờ tick | `uart_rx_ctrl.v` | P4.1, P4.3, P4.4, P4.5, P5.1, P5.2, P7.1 (RXDATA sai vì bỏ lỡ start bit) |
| `rts_n` tổ hợp theo `rx_dis \| rx_done` | `uart_regs.v` | P7.1 (`ap_rts_eq`) |
| tick thấy sườn start = tick 1 | `uart_rx_dp.v` | cửa sổ thời gian `rx_done` trong `h_lib` |
| `rx_busy` về 0 cùng chu kỳ `rx_done` lên 1 | `uart_rx_dp.v` | kiểm tra đọc STAT trong `h_lib` |
| E3 cho TXDATA chỉ xét khi `pstrb[0] = 1` | `uart_regs.v` | SI-04 trong testplan |

Sau đó test D1.03 của đội tìm thêm một lỗi: bộ đồng bộ `rx` reset về 1, nên khi presetn thả ra giữa một khung, `armed` bật nhầm và bộ thu nhận khung rác. Cách sửa: `sync2` của `rx` reset về 0 ([apb_uart_core.v](../rtl/apb_uart_core.v)).

RTL cũ qua 13/20 test P. 7 test fail đều do hai chỗ sửa đầu: chỉ sửa `armed` thì qua thêm 6 test, P7.1 còn lỗi `ap_rts_eq` và qua khi sửa thêm `rts_n`. Ba chỗ sau không làm đổi kết quả test P, chúng nhắm vào các tiêu chí của test H.
