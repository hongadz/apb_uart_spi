# Kế hoạch sơ đồ FSM và waveform

Nguồn duy nhất cho mục 1–3 là RTL trong `rtl/`. Số dòng ghi theo dạng `tệp.v:dòng`. Chỗ `docs/` nói khác RTL được ghi ở mục 4, không sửa ở đâu cả.

Quy ước:
- ★ là trạng thái reset (giá trị nạp khi `rst_n` / `presetn` = 0).
- "Giữ" là cạnh tự quay về chính trạng thái đó khi không điều kiện nào khác đúng.
- Mọi FSM là Moore cho trạng thái, Mealy cho lệnh `dp_*` (lệnh là tổ hợp của trạng thái hiện tại và đầu vào).
- Mọi flip-flop chạy bằng một clock duy nhất `pclk` (trong wrapper là `clk`), reset bất đồng bộ mức thấp.

---

## 1. FSM

### 1.1 `uart_tx_ctrl` — thanh ghi trạng thái `state` [2:0]

Khai báo: `uart_tx_ctrl.v:26-32` (localparam), `uart_tx_ctrl.v:34` (`reg [2:0] state`), cập nhật ở `uart_tx_ctrl.v:38-44`.

| State | Mã | Ghi chú |
|---|---|---|
| `S_IDLE` ★ | 3'd0 | `uart_tx_ctrl.v:40` |
| `S_WAIT` | 3'd1 | chờ `cts_s` = 0 tại một `tick` |
| `S_START` | 3'd2 | |
| `S_DATA` | 3'd3 | |
| `S_PAR` | 3'd4 | |
| `S_STOP1` | 3'd5 | |
| `S_STOP2` | 3'd6 | |

| Module | Thanh ghi | Từ → Đến | Điều kiện (tên RTL) | Dòng |
|---|---|---|---|---|
| uart_tx_ctrl | state | S_IDLE → S_WAIT | `start` | 52-54 |
| uart_tx_ctrl | state | S_IDLE → S_IDLE (giữ) | `!start` | 55-56 |
| uart_tx_ctrl | state | S_WAIT → S_START | `tick && !cts_s` | 59-62 |
| uart_tx_ctrl | state | S_WAIT → S_WAIT (giữ) | còn lại | 63-64 |
| uart_tx_ctrl | state | S_START → S_DATA | `bit_end` | 67-69 |
| uart_tx_ctrl | state | S_START → S_START (giữ) | `!bit_end` | 70-71 |
| uart_tx_ctrl | state | S_DATA → S_PAR | `bit_end && last_bit && parity_en` | 74-77 |
| uart_tx_ctrl | state | S_DATA → S_STOP1 | `bit_end && last_bit && !parity_en` | 75, 78-79 |
| uart_tx_ctrl | state | S_DATA → S_DATA (giữ) | `!(bit_end && last_bit)` | 81-82 |
| uart_tx_ctrl | state | S_PAR → S_STOP1 | `bit_end` | 85-87 |
| uart_tx_ctrl | state | S_PAR → S_PAR (giữ) | `!bit_end` | 88-89 |
| uart_tx_ctrl | state | S_STOP1 → S_STOP2 | `bit_end && stop_bits` | 92-95 |
| uart_tx_ctrl | state | S_STOP1 → S_IDLE | `bit_end && !stop_bits` | 93, 96-97 |
| uart_tx_ctrl | state | S_STOP1 → S_STOP1 (giữ) | `!bit_end` | 99-100 |
| uart_tx_ctrl | state | S_STOP2 → S_IDLE | `bit_end` | 103-105 |
| uart_tx_ctrl | state | S_STOP2 → S_STOP2 (giữ) | `!bit_end` | 106-107 |
| uart_tx_ctrl | state | mã 3'd7 → S_IDLE | `default` (không tới được) | 111 |

Cạnh ép (thắng mọi cạnh trên, từ mọi state):

| Điều kiện | Đến | Dòng |
|---|---|---|
| `srst` | S_IDLE | 48-49 |

Lệnh Mealy cho datapath (tất cả nhân với `run = ~srst`, `uart_tx_ctrl.v:118`):

| Lệnh | Biểu thức | Dòng |
|---|---|---|
| `dp_srst` | `srst` | 120 |
| `dp_load` | `S_IDLE & start` | 121 |
| `dp_start` | `S_WAIT & tick & ~cts_s` | 122 |
| `dp_first` | `S_START & bit_end` | 123 |
| `dp_next` | `S_DATA & bit_end & ~last_bit` | 124 |
| `dp_par` | `S_DATA & bit_end & last_bit & parity_en` | 125 |
| `dp_stop` | `(S_DATA & bit_end & last_bit & ~parity_en) \| (S_PAR & bit_end)` | 126-127 |
| `dp_done` | `bit_end & ((S_STOP1 & ~stop_bits) \| S_STOP2)` | 128 |

Đầu vào cờ: `bit_end = tick & (tick_cnt == 15)` (`uart_tx_dp.v:47`), `last_bit = (bit_cnt == data_bits + 4)` (`uart_tx_dp.v:48`).

### 1.2 `uart_rx_ctrl` — thanh ghi trạng thái `state` [2:0]

Khai báo: `uart_rx_ctrl.v:35-40`, `uart_rx_ctrl.v:42`, cập nhật ở `uart_rx_ctrl.v:48-54`.

| State | Mã | Ghi chú |
|---|---|---|
| `S_IDLE` ★ | 3'd0 | `uart_rx_ctrl.v:50` |
| `S_START` | 3'd1 | kiểm tra lại start bit ở `samp` |
| `S_DATA` | 3'd2 | |
| `S_PAR` | 3'd3 | |
| `S_STOP1` | 3'd4 | |
| `S_STOP2` | 3'd5 | |

| Module | Thanh ghi | Từ → Đến | Điều kiện (tên RTL) | Dòng |
|---|---|---|---|---|
| uart_rx_ctrl | state | S_IDLE → S_START | `tick && !rx_s && armed` | 62-64 |
| uart_rx_ctrl | state | S_IDLE → S_IDLE (giữ) | còn lại | 65-66 |
| uart_rx_ctrl | state | S_START → S_IDLE | `samp && rx_s` (start giả) | 69-71 |
| uart_rx_ctrl | state | S_START → S_DATA | `!(samp && rx_s) && bit_end` | 72-73 |
| uart_rx_ctrl | state | S_START → S_START (giữ) | còn lại | 74-75 |
| uart_rx_ctrl | state | S_DATA → S_PAR | `bit_end && last_bit && parity_en` | 78-81 |
| uart_rx_ctrl | state | S_DATA → S_STOP1 | `bit_end && last_bit && !parity_en` | 79, 82-83 |
| uart_rx_ctrl | state | S_DATA → S_DATA (giữ) | `!(bit_end && last_bit)` | 85-86 |
| uart_rx_ctrl | state | S_PAR → S_STOP1 | `bit_end` | 89-91 |
| uart_rx_ctrl | state | S_PAR → S_PAR (giữ) | `!bit_end` | 92-93 |
| uart_rx_ctrl | state | S_STOP1 → S_IDLE | `samp && !stop_bits` (giữa stop bit cuối) | 96-98 |
| uart_rx_ctrl | state | S_STOP1 → S_STOP2 | `!(samp && !stop_bits) && bit_end` | 99-100 |
| uart_rx_ctrl | state | S_STOP1 → S_STOP1 (giữ) | còn lại | 101-102 |
| uart_rx_ctrl | state | S_STOP2 → S_IDLE | `samp` | 105-107 |
| uart_rx_ctrl | state | S_STOP2 → S_STOP2 (giữ) | `!samp` | 108-109 |
| uart_rx_ctrl | state | mã 3'd6, 3'd7 → S_IDLE | `default` (không tới được) | 113 |

Ghi chú: với `stop_bits` = 0, `samp` (tick_cnt = 7) luôn tới trước `bit_end` (tick_cnt = 15), nên S_STOP1 → S_STOP2 chỉ xảy ra khi `stop_bits` = 1.

Cạnh ép (thắng mọi cạnh trên, từ mọi state):

| Điều kiện | Đến | Dòng |
|---|---|---|
| `!run`, với `run = ~srst & rx_en` (tức `srst` = 1 hoặc `rx_en` = 0) | S_IDLE | 45, 58-59 |

Lệnh Mealy cho datapath:

| Lệnh | Biểu thức | Dòng |
|---|---|---|
| `dp_srst` | `srst` | 120 |
| `dp_abort` | `~srst & ~rx_en` | 121 |
| `dp_arm` | `run & S_IDLE & rx_s` | 124 |
| `dp_cnt_clr` | `run & S_IDLE & tick & ~rx_s & armed` | 125 |
| `dp_accept` | `run & S_START & samp & ~rx_s` | 126 |
| `dp_bit_clr` | `run & S_START & bit_end` | 127 |
| `dp_sample_data` | `run & S_DATA & samp` | 128 |
| `dp_next_bit` | `run & S_DATA & bit_end & ~last_bit` | 129 |
| `dp_sample_par` | `run & S_PAR & samp` | 130 |
| `dp_sample_stop` | `run & (S_STOP1 \| S_STOP2) & samp` | 131 |
| `dp_done` | `run & samp & ((S_STOP1 & ~stop_bits) \| S_STOP2)` | 132 |

Đầu vào cờ: `samp = tick & (tick_cnt == 7)` (`uart_rx_dp.v:43`), `bit_end = tick & (tick_cnt == 15)` (`uart_rx_dp.v:44`), `last_bit` (`uart_rx_dp.v:45`), `armed` (`uart_rx_dp.v:101-113`). `dp_cnt_clr` nạp `tick_cnt` = 1 (`uart_rx_dp.v:60-62`), nên `samp` rơi vào tick thứ 8 tính từ tick thấy sườn start.

### 1.3 `spi2apb_ctrl` FSM khung SPI — thanh ghi `fst` [2:0]

Khai báo: `spi2apb_ctrl.v:34-38`, `spi2apb_ctrl.v:44`, cập nhật ở `spi2apb_ctrl.v:48-54`.

| State | Mã | Ghi chú |
|---|---|---|
| `F_CMD` ★ | 3'd0 | bit 0–7 |
| `F_PAD` | 3'd1 | bit 8–15 |
| `F_DATA` | 3'd2 | bit 16–47 |
| `F_STAT` | 3'd3 | bit 48–55 |
| `F_DONE` | 3'd4 | sau sườn lên thứ 56, bỏ qua SCLK |

`cnt_next = bit_cnt + 1` (`spi2apb_dp.v:51`); `bit_cnt` là số sườn lên đã nhận.

| Module | Thanh ghi | Từ → Đến | Điều kiện (tên RTL) | Dòng |
|---|---|---|---|---|
| spi2apb_ctrl | fst | F_CMD → F_PAD | `sclk_rise && cnt_next == 6'd8` | 59-63 |
| spi2apb_ctrl | fst | F_CMD → F_CMD (giữ) | `sclk_rise && cnt_next != 8` | 64-65 |
| spi2apb_ctrl | fst | F_PAD → F_DATA | `sclk_rise && cnt_next == 6'd16` | 68-70 |
| spi2apb_ctrl | fst | F_PAD → F_PAD (giữ) | `sclk_rise && cnt_next != 16` | 71-72 |
| spi2apb_ctrl | fst | F_DATA → F_STAT | `sclk_rise && cnt_next == 6'd48` | 75-77 |
| spi2apb_ctrl | fst | F_DATA → F_DATA (giữ) | `sclk_rise && cnt_next != 48` | 78-79 |
| spi2apb_ctrl | fst | F_STAT → F_DONE | `sclk_rise && cnt_next == 6'd56` | 82-84 |
| spi2apb_ctrl | fst | F_STAT → F_STAT (giữ) | `sclk_rise && cnt_next != 56` | 85-86 |
| spi2apb_ctrl | fst | F_DONE → F_DONE (giữ) | `sclk_rise` | 89-90 |
| spi2apb_ctrl | fst | mọi state (giữ) | `!sclk_rise` | 96-97 |
| spi2apb_ctrl | fst | mã 5–7 → F_CMD | `default` (không tới được) | 93 |

Cạnh ép (thắng mọi cạnh trên, từ mọi state):

| Điều kiện | Đến | Dòng |
|---|---|---|
| `cs_s` (cs_n đã qua sync2) | F_CMD | 57-58 |

Lệnh phía SPI:

| Lệnh | Biểu thức | Dòng |
|---|---|---|
| `shift_ok` (wire) | `~cs_s & sclk_rise & (fst != F_DONE)` | 102 |
| `fall_ok` (wire) | `~cs_s & sclk_fall` | 103 |
| `dp_clr` | `cs_s` | 105 |
| `dp_shift_in` | `shift_ok` | 106 |
| `dp_cmd` | `shift_ok & F_CMD & cnt_next == 8` | 107 |
| `req_rd` | `dp_cmd & cmd_ok_nx & cmd_rd_nx` | 108 |
| `req_wr` | `shift_ok & F_DATA & cnt_next == 48 & cmd_rw & ~cmd_err` | 109 |
| `dp_miso_sh` | `fall_ok & F_DATA` | 112 |
| `dp_miso_ce` | `fall_ok & F_STAT & bit_cnt == 54` | 113 |
| `dp_miso_pe` | `fall_ok & F_STAT & bit_cnt == 55` | 114 |
| `dp_miso_0` | `fall_ok & ~(dp_miso_sh \| dp_miso_ce \| dp_miso_pe)` | 115 |

### 1.4 `spi2apb_ctrl` FSM APB master — thanh ghi `ast` [1:0]

Khai báo: `spi2apb_ctrl.v:40-42`, `spi2apb_ctrl.v:45`, cập nhật ở `spi2apb_ctrl.v:118-124`.

| State | Mã | Ghi chú |
|---|---|---|
| `A_IDLE` ★ | 2'd0 | |
| `A_SETUP` | 2'd1 | |
| `A_ACCESS` | 2'd2 | |

| Module | Thanh ghi | Từ → Đến | Điều kiện (tên RTL) | Dòng |
|---|---|---|---|---|
| spi2apb_ctrl | ast | A_IDLE → A_IDLE (giữ) | không có `req_rd`/`req_wr` | 131-132 |
| spi2apb_ctrl | ast | A_SETUP → A_ACCESS | luôn (không điều kiện) | 134-135 |
| spi2apb_ctrl | ast | A_ACCESS → A_IDLE | `pready` | 137-139 |
| spi2apb_ctrl | ast | A_ACCESS → A_ACCESS (giữ) | `!pready` (không xảy ra vì `pready` = 1) | 140-141 |
| spi2apb_ctrl | ast | mã 2'd3 → A_IDLE | `default` (không tới được) | 145 |

Cạnh ép (thắng mọi cạnh trên, từ mọi state, kể cả A_SETUP và A_ACCESS):

| Điều kiện | Đến | Dòng |
|---|---|---|
| `req_rd \|\| req_wr` | A_SETUP | 127-128 |

Không có cạnh ép theo `cs_s`: giao dịch APB đã phát chạy hết khi `cs_n` lên.

Lệnh:

| Lệnh | Biểu thức | Dòng |
|---|---|---|
| `dp_penable` | `ast == A_SETUP` | 151 |
| `dp_apb_end` | `ast == A_ACCESS & pready` | 152 |

---

## 2. Tín hiệu cho waveform

Giá trị reset ghi "—" là tín hiệu tổ hợp hoặc đầu vào từ bên ngoài (không có thanh ghi riêng).

### 2.1 Kiểm tra `pready` và `pslverr`

- **`pready` luôn bằng 1.** `assign pready = 1'b1;` (`apb_slave.v:32`). Không có wait state. Vì vậy trong `spi2apb_ctrl`, A_ACCESS luôn kéo dài đúng 1 chu kỳ (`spi2apb_ctrl.v:138`).
- **`pslverr` chỉ bật ở pha ACCESS.** `pslverr = (wr_en | rd_en) & reg_err` (`apb_slave.v:33`), với `wr_en = psel & penable & pwrite` và `rd_en = psel & penable & ~pwrite` (`apb_slave.v:26-27`). Đây là tổ hợp, nên `pslverr` = 1 đúng trong chu kỳ `psel` = 1 và `penable` = 1, bằng 0 ở pha SETUP và khi rảnh.
  - Khi đi qua `spi2apb`, `pslverr` được chốt vào `err_q` ở `dp_apb_end` (`spi2apb_dp.v:117-118`), rồi ra MISO ở bit 55 (`spi2apb_ctrl.v:114`, `spi2apb_dp.v:147-148`).
- `prdata = rd_en ? reg_rdata : 0` (`apb_slave.v:34`), cũng chỉ khác 0 ở pha ACCESS của lệnh đọc. `reg_rdata` = 0 khi `rd_en` = 0 hoặc `addr_ok` = 0 (`uart_regs.v:273-287`).
- Thanh ghi đổi ở sườn `pclk` kết thúc pha ACCESS (mọi lệnh ghi dùng `wr_ok = wr_en & ~reg_err`, `uart_regs.v:93`).

### 2.2 Nhóm APB và thanh ghi (W1, W2, W3; cũng dùng ở W8, W9)

| Tín hiệu | Module | Rộng | Reset | Nguồn |
|---|---|---|---|---|
| `pclk` | apb_uart_core | 1 | — | cổng |
| `presetn` | apb_uart_core | 1 | — | cổng |
| `psel` | apb_uart_core (vào); spi2apb_dp (ra) | 1 | — ; 0 trong spi2apb | `spi2apb_dp.v:159` |
| `penable` | như trên | 1 | — ; 0 | `spi2apb_dp.v:171` |
| `pwrite` | như trên | 1 | — ; 0 | `spi2apb_dp.v:185` |
| `paddr` | như trên | 12 | — ; 0 | `spi2apb_dp.v:221` |
| `pstrb` | như trên | 4 | — ; 0 | `spi2apb_dp.v:197` |
| `pwdata` | như trên | 32 | — ; 0 | `spi2apb_dp.v:209` |
| `pready` | apb_slave | 1 | hằng 1 | `apb_slave.v:32` |
| `pslverr` | apb_slave | 1 | — | `apb_slave.v:33` |
| `prdata` | apb_slave | 32 | — | `apb_slave.v:34` |
| `wr_en`, `rd_en` | apb_slave | 1 | — | `apb_slave.v:26-27` |
| `idx` | uart_regs | 3 | — | `uart_regs.v:66` |
| `addr_ok` | uart_regs | 1 | — | `uart_regs.v:67` |
| `sel_tx` … `sel_ier` | uart_regs | 1 | — | `uart_regs.v:69-75` |
| `reg_err` (= e1\|…\|e5) | uart_regs | 1 | — | `uart_regs.v:84-90` |
| `wr_ok` | uart_regs | 1 | — | `uart_regs.v:93` |
| `rdata` | uart_regs | 32 | — | `uart_regs.v:273-287` |
| `tx_data` | uart_regs | 8 | 8'h00 | `uart_regs.v:105` |
| `cfg` | uart_regs | 7 | 7'h00 | `uart_regs.v:117` |
| `baud` | uart_regs | 16 | 16'h900D | `uart_regs.v:141, 153` |
| `ier` | uart_regs | 3 | 3'h0 | `uart_regs.v:129` |
| `stat` | uart_regs | 8 | 8'h01 (vì `tx_done` = 1) | `uart_regs.v:271` |
| `tx_start` | uart_regs | 1 | — | `uart_regs.v:99` |
| `srst` | uart_regs | 1 | 0 | `uart_regs.v:166` |
| `baud_clr` | uart_regs | 1 | — | `uart_regs.v:100` |

### 2.3 Nhóm UART TX (W4, W5)

| Tín hiệu | Module | Rộng | Reset | Nguồn |
|---|---|---|---|---|
| `tick` | uart_baud_gen | 1 | 0 | `uart_baud_gen.v:51` |
| `cnt` | uart_baud_gen | 12 | 0 | `uart_baud_gen.v:25` |
| `acc` | uart_baud_gen | 4 | 0 | `uart_baud_gen.v:38` |
| `cts_n` | apb_uart_core (chân) | 1 | — | cổng |
| `cts_s` | sync2 `u_sync_cts` | 1 | 1 (`RST_VAL` = 1) | `apb_uart_core.v:68` |
| `state` | uart_tx_ctrl | 3 | S_IDLE | `uart_tx_ctrl.v:40` |
| `dp_load`, `dp_start`, `dp_first`, `dp_next`, `dp_par`, `dp_stop`, `dp_done` | uart_tx_ctrl | 1 | — | `uart_tx_ctrl.v:121-128` |
| `tick_cnt` | uart_tx_dp | 4 | 0 | `uart_tx_dp.v:53` |
| `bit_cnt` | uart_tx_dp | 3 | 0 | `uart_tx_dp.v:68` |
| `bit_end` | uart_tx_dp | 1 | — | `uart_tx_dp.v:47` |
| `last_bit` | uart_tx_dp | 1 | — | `uart_tx_dp.v:48` |
| `shreg` | uart_tx_dp | 8 | 0 | `uart_tx_dp.v:83` |
| `par` | uart_tx_dp | 1 | 0 | `uart_tx_dp.v:98` |
| `tx` | uart_tx_dp | 1 | 1 | `uart_tx_dp.v:111` |
| `tx_done` | uart_tx_dp | 1 | 1 | `uart_tx_dp.v:132` |

### 2.4 Nhóm UART RX (W6, W7)

| Tín hiệu | Module | Rộng | Reset | Nguồn |
|---|---|---|---|---|
| `tick` | uart_baud_gen | 1 | 0 | `uart_baud_gen.v:51` |
| `rx` | apb_uart_core (chân) | 1 | — | cổng |
| `rx_s` | sync2 `u_sync_rx` | 1 | 0 (`RST_VAL` = 0) | `apb_uart_core.v:67` |
| `state` | uart_rx_ctrl | 3 | S_IDLE | `uart_rx_ctrl.v:50` |
| `dp_arm`, `dp_cnt_clr`, `dp_accept`, `dp_sample_data`, `dp_sample_par`, `dp_sample_stop`, `dp_done` | uart_rx_ctrl | 1 | — | `uart_rx_ctrl.v:124-132` |
| `armed` | uart_rx_dp | 1 | 0 | `uart_rx_dp.v:103` |
| `tick_cnt` | uart_rx_dp | 4 | 0 | `uart_rx_dp.v:57` |
| `samp` | uart_rx_dp | 1 | — | `uart_rx_dp.v:43` |
| `bit_end` | uart_rx_dp | 1 | — | `uart_rx_dp.v:44` |
| `bit_cnt` | uart_rx_dp | 3 | 0 | `uart_rx_dp.v:73` |
| `par_acc` | uart_rx_dp | 1 | 0 | `uart_rx_dp.v:88` |
| `data` (= `rx_word`) | uart_rx_dp | 8 | 0 | `uart_rx_dp.v:146` |
| `perr` (= `rx_perr`) | uart_rx_dp | 1 | 0 | `uart_rx_dp.v:167` |
| `ferr` (= `rx_ferr`) | uart_rx_dp | 1 | 0 | `uart_rx_dp.v:184` |
| `busy` (= `rx_busy`) | uart_rx_dp | 1 | 0 | `uart_rx_dp.v:118` |
| `rx_valid` | uart_rx_dp | 1 | 0 | `uart_rx_dp.v:133` |
| `rx_new`, `rx_ovr`, `rd_rx` | uart_regs | 1 | — | `uart_regs.v:95-97` |
| `rx_data` | uart_regs | 8 | 0 | `uart_regs.v:178` |
| `rx_done` | uart_regs | 1 | 0 | `uart_regs.v:190` |
| `parity_err` | uart_regs | 1 | 0 | `uart_regs.v:204` |
| `frame_err` | uart_regs | 1 | 0 | `uart_regs.v:218` |
| `overrun` | uart_regs | 1 | 0 | `uart_regs.v:232` |
| `irq_q` (= `irq`) | uart_regs | 1 | 0 | `uart_regs.v:247, 267` |
| `rts_n_q` | uart_regs | 1 | 1 | `uart_regs.v:261` |
| `rts_n` | uart_regs | 1 | — (= 1 trong reset vì `rts_n_q` = 1) | `uart_regs.v:268` |

### 2.5 Nhóm SPI (W8, W9) — trong `tt_um_hust_apb_uart`

| Tín hiệu | Module | Rộng | Reset | Nguồn |
|---|---|---|---|---|
| `clk`, `rst_n` | tt_um_hust_apb_uart | 1 | — | cổng |
| `spi_cs_n` = `ui_in[2]` | tt_um_hust_apb_uart | 1 | — | `tt_um_hust_apb_uart.v:22` |
| `spi_sclk` = `ui_in[3]` | tt_um_hust_apb_uart | 1 | — | `tt_um_hust_apb_uart.v:22` |
| `spi_mosi` = `ui_in[4]` | tt_um_hust_apb_uart | 1 | — | `tt_um_hust_apb_uart.v:22` |
| `spi_miso` = `uo_out[2]` | spi2apb | 1 | 0 | `spi2apb.v:67`, `tt_um_hust_apb_uart.v:37` |
| `cs_s` | sync2 `u_sync_cs` | 1 | 1 | `spi2apb.v:28` |
| `sclk_s` | sync2 `u_sync_sclk` | 1 | 0 | `spi2apb.v:29` |
| `mosi_s` | sync2 `u_sync_mosi` | 1 | 0 | `spi2apb.v:30` |
| `sclk_d` | spi2apb_dp | 1 | 0 | `spi2apb_dp.v:60` |
| `sclk_rise`, `sclk_fall` | spi2apb_dp | 1 | — | `spi2apb_dp.v:49-50` |
| `bit_cnt` | spi2apb_dp | 6 | 0 | `spi2apb_dp.v:68` |
| `fst` | spi2apb_ctrl | 3 | F_CMD | `spi2apb_ctrl.v:50` |
| `ast` | spi2apb_ctrl | 2 | A_IDLE | `spi2apb_ctrl.v:120` |
| `in_sr` | spi2apb_dp | 32 | 0 | `spi2apb_dp.v:80` |
| `cmd_rw` | spi2apb_dp | 1 | 0 | `spi2apb_dp.v:90` |
| `cmd_err` | spi2apb_dp | 1 | 0 | `spi2apb_dp.v:102` |
| `dp_cmd`, `req_rd`, `req_wr` | spi2apb_ctrl | 1 | — | `spi2apb_ctrl.v:107-109` |
| `dp_penable`, `dp_apb_end` | spi2apb_ctrl | 1 | — | `spi2apb_ctrl.v:151-152` |
| `psel`, `penable`, `pwrite`, `paddr`, `pstrb`, `pwdata` | spi2apb_dp | 1/1/1/12/4/32 | 0 | `spi2apb_dp.v:159-221` |
| `prdata`, `pready`, `pslverr` | apb_slave (qua apb_uart_core) | 32/1/1 | —/1/— | `apb_slave.v:32-34` |
| `err_q` | spi2apb_dp | 1 | 0 | `spi2apb_dp.v:114` |
| `out_sr` | spi2apb_dp | 32 | 0 | `spi2apb_dp.v:126` |
| `dp_miso_sh`, `dp_miso_ce`, `dp_miso_pe`, `dp_miso_0` | spi2apb_ctrl | 1 | — | `spi2apb_ctrl.v:112-115` |
| `miso_q` | spi2apb_dp | 1 | 0 | `spi2apb_dp.v:140` |

---

## 3. Danh sách waveform

Thông số chung: `pclk` 25 MHz (40 ns). BAUD reset 0x900D → div_int = 13, div_frac = 9; một bit dài L = 16·13 + 9 = 217 chu kỳ `pclk`; khoảng cách hai `tick` là 13 hoặc 14 chu kỳ (`uart_baud_gen.v:18-20`). SPI dùng nửa chu kỳ SCLK = 5·T_pclk (2,5 MHz).

Chu kỳ APB (một master chuẩn, hoặc `spi2apb`): chu kỳ SETUP có `psel` = 1, `penable` = 0. Chu kỳ ACCESS có `psel` = 1, `penable` = 1, và `pready` = 1 nên kết thúc ngay. Thanh ghi đổi ở sườn cuối chu kỳ ACCESS.

### W1 — APB ghi TXDATA = 0x41

- Cấu hình: sau reset, `tx_done` = 1.
- Tín hiệu: nhóm 2.2 (`psel`, `penable`, `pwrite`, `paddr` = 0x000, `pstrb` = 4'hF, `pwdata` = 0x0000_0041, `pready`, `pslverr`, `wr_en`, `addr_ok`, `sel_tx`, `reg_err`, `wr_ok`, `tx_data`).
- Sự kiện:
  - ACCESS: `wr_en` = 1, `addr_ok` = 1, `sel_tx` = 1, `reg_err` = 0 (e3 = 0 vì `tx_done` = 1, `uart_regs.v:86`), `wr_ok` = 1, `pslverr` = 0.
  - Sườn kết thúc ACCESS: `tx_data` 0x00 → 0x41 (`uart_regs.v:108-109`).
- Không phát khung: TXDATA không tự khởi động bộ phát, cần ghi CTRL.start_tx (xem W4).

### W2 — APB đọc STAT

- Cấu hình: sau reset, rảnh.
- Tín hiệu: nhóm 2.2 (`paddr` = 0x010, `pwrite` = 0, `rd_en`, `idx` = 4, `addr_ok`, `rdata`, `prdata`, `pslverr`, `stat`).
- Sự kiện: ACCESS: `rd_en` = 1, `rdata` = {24'd0, `stat`} = 0x0000_0001 (`uart_regs.v:279`), `prdata` = `rdata` (`apb_slave.v:34`), `pslverr` = 0. Ngoài ACCESS, `prdata` = 0.
- Đọc STAT không có tác dụng phụ (`rd_rx` chỉ cho idx 1, `uart_regs.v:95`).

### W3 — APB ghi địa chỉ không hợp lệ → `pslverr`

- Ví dụ: ghi `paddr` = 0x01C (idx = 7), `pwdata` bất kỳ, `pstrb` = 4'hF. Một biến thể khác là ghi 0x001 (không căn word).
- Tín hiệu: nhóm 2.2 (`addr_ok`, `reg_err`, `pslverr`, `wr_ok`, các thanh ghi RW để thấy không đổi).
- Sự kiện:
  - ACCESS: `addr_ok` = 0 (`uart_regs.v:67`), e1 = `access & ~addr_ok` = 1 (`uart_regs.v:84`), `reg_err` = 1, `pslverr` = 1 đúng một chu kỳ (`apb_slave.v:33`).
  - `wr_ok` = 0, nên không thanh ghi nào đổi.
  - SETUP: `pslverr` = 0.

### W4 — UART TX 8N1, byte 0x41, `cts_n` = 0

- Cấu hình:
  - CFG = 0x03: `data_bits` = 2'b11, `stop_bits` = 0, `parity_en` = 0.
  - TXDATA = 0x41.
  - Ghi CTRL = 0x01 với `pstrb[0]` = 1.
  - `cts_n` = 0 từ trước, nên `cts_s` = 0.
- Tín hiệu: nhóm 2.3 và `tx_start`.
- Sự kiện:
  1. ACCESS của lệnh ghi CTRL: `tx_start` = 1 (`uart_regs.v:99`), `dp_load` = 1 (`uart_tx_ctrl.v:121`). Ở sườn kế: `shreg` = 0x41, `par` = ^0x41 = 0, `tx_done` = 0, `state` = S_WAIT.
  2. `tick` đầu tiên với `cts_s` = 0: `dp_start` = 1, nên `tx` = 0 (start bit) và `tick_cnt` = 0. `state` = S_START.
  3. Mỗi `bit_end` (tick có `tick_cnt` = 15) sang bit kế:
     - `dp_first`: `tx` = `shreg[0]`.
     - `dp_next`: `tx` = `shreg[1]`, `shreg` dịch phải, `bit_cnt` +1.
     - Bit dữ liệu ra LSB trước: 1, 0, 0, 0, 0, 0, 1, 0.
  4. Bit cuối (`last_bit` = 1, `bit_cnt` = 7): `dp_stop`, `tx` = 1, `state` = S_STOP1.
  5. `bit_end` ở S_STOP1 với `stop_bits` = 0: `dp_done`, `tx_done` = 1 (`uart_tx_dp.v:137-138`), `state` = S_IDLE.
- Độ dài: 10 bit × 16 tick. Start bit bắt đầu ở `tick` đầu tiên sau `dp_load`, nên trễ 0–14 chu kỳ so với lệnh ghi.

### W5 — UART TX 7E2, `cts_n` = 1 lúc `start_tx` rồi hạ xuống 0

- Cấu hình:
  - CFG = 0x1E: `data_bits` = 2'b10, `stop_bits` = 1, `parity_en` = 1, `parity_type` = 1 (chẵn).
  - TXDATA = 0x41.
  - `cts_n` = 1 khi ghi CTRL.start_tx, hạ xuống 0 sau vài bit.
- Tín hiệu: nhóm 2.3 và `cts_n`, `cts_s`, `dp_par`, `par`.
- Sự kiện:
  1. `dp_load`: `shreg` = 0x41 & 0x7F = 0x41 (`uart_tx_dp.v:35-44`), `par` = 0, `tx_done` = 0, `state` = S_WAIT. `tx` giữ 1.
  2. Ở S_WAIT: `tick` vẫn chạy nhưng `cts_s` = 1, nên `state` giữ S_WAIT (`uart_tx_ctrl.v:61-64`).
  3. `cts_n` = 0 → `cts_s` = 0 sau 2 chu kỳ (sync2). Ở `tick` kế tiếp: `dp_start`, `state` = S_START.
  4. 7 bit dữ liệu (`last_bit` khi `bit_cnt` = 6). Sau đó `dp_par`, `tx` = `par ^ ~parity_type` = 0 (`uart_tx_dp.v:120-121`), `state` = S_PAR.
  5. `dp_stop`, `state` = S_STOP1. Ở `bit_end` của S_STOP1, sang S_STOP2 (không có `dp_done`).
  6. `bit_end` ở S_STOP2: `dp_done`, `tx_done` = 1, `state` = S_IDLE.
- Biến thể nên vẽ thêm: `cts_n` lên 1 giữa khung không ảnh hưởng, vì `cts_s` chỉ được xét ở S_WAIT.

### W6 — UART RX 8O1 có lỗi parity → `parity_err`, `irq`

- Cấu hình:
  - CFG = 0x0B: `data_bits` = 2'b11, `parity_en` = 1, `parity_type` = 0 (lẻ), `stop_bits` = 0.
  - IER = 0x4 (`err_ie`).
  - Bên ngoài phát 0x41 với bit parity = 0. Parity lẻ đúng phải là 1, vì 0x41 có hai bit 1.
- Tín hiệu: nhóm 2.4.
- Sự kiện:
  1. Đường nghỉ `rx_s` = 1 ở S_IDLE: `dp_arm`, `armed` = 1 (`uart_rx_dp.v:106-107`).
  2. `tick` đầu tiên thấy `rx_s` = 0: `dp_cnt_clr`, `tick_cnt` = 1, `state` = S_START.
  3. `samp` (tick_cnt = 7) với `rx_s` = 0: `dp_accept`, `busy` = 1, `data` = 0, `par_acc` = 0.
  4. `bit_end`: `dp_bit_clr`, `state` = S_DATA. Mỗi `samp`: `data[bit_cnt]` ← `rx_s`, `par_acc` ^= `rx_s`. Mỗi `bit_end` không phải bit cuối: `bit_cnt` +1.
  5. Bit cuối: `state` = S_PAR. `samp`: `perr` = `par_acc ^ rx_s ^ ~parity_type` = 0 ^ 0 ^ 1 = 1 (`uart_rx_dp.v:174-175`).
  6. S_STOP1: `samp` với `rx_s` = 1: `dp_sample_stop` (`ferr` giữ 0), `dp_done`, `state` = S_IDLE ngay giữa stop bit.
  7. Chu kỳ kế: `rx_valid` = 1 (1 chu kỳ). `busy` → 0 (`uart_rx_dp.v:123-124`).
  8. Cùng chu kỳ `rx_valid`: `rx_new` = 1 (`uart_regs.v:96`). Ở sườn kế: `rx_data` = 0x41, `rx_done` = 1, `parity_err` = 1.
  9. Chu kỳ sau nữa: `irq_q` = 1 (`uart_regs.v:251-253`).
  10. `rts_n` = 1 cùng lúc `rx_done` = 1 (`uart_regs.v:268`).
- Có thể nối thêm một lệnh đọc RXDATA (`rd_rx`). Sau lệnh đọc, `rx_done` = 0, `parity_err` = 0, rồi `irq_q` = 0 một chu kỳ sau.

### W7 — UART RX start giả (xung 0 ngắn hơn nửa bit) → về S_IDLE

- Cấu hình: 8N1, `armed` = 1. `rx` = 0 trong khoảng 0,3 bit (≈ 65 chu kỳ) rồi lên lại 1.
- Tín hiệu: `rx`, `rx_s`, `tick`, `state` (uart_rx_ctrl), `dp_cnt_clr`, `tick_cnt`, `samp`, `dp_accept`, `busy`, `armed`.
- Sự kiện:
  1. `tick` thấy `rx_s` = 0: `dp_cnt_clr`, `tick_cnt` = 1, `state` = S_START.
  2. `tick_cnt` tăng mỗi `tick`. Tới `samp` (tick_cnt = 7, tức tick thứ 8 tính từ sườn): `rx_s` đã về 1, nên `state` = S_IDLE (`uart_rx_ctrl.v:70-71`).
  3. `dp_accept` không bật, nên `busy` giữ 0 và không có `rx_valid`.
  4. `armed` vẫn = 1. Ở S_IDLE, `dp_arm` lại bật vì `rx_s` = 1.
- Ngưỡng theo RTL: xung bị coi là start giả nếu `rx_s` đã về 1 tại `samp`. Tức là độ rộng xung (đo sau sync2) ngắn hơn khoảng 7–8 tick tính từ tick thấy sườn.

### W8 — SPI ghi TXDATA: MOSI 80 00 00 00 00 41 00

- Cấu hình: trong `tt_um_hust_apb_uart`, `tx_done` = 1. Byte lệnh 0x80: `rw` = 1, [6:4] = 000, a = 0, nên `paddr` = 0x000.
- Tín hiệu: nhóm 2.5 và nhóm 2.2 (`wr_en`, `sel_tx`, `tx_data`).
- Sự kiện:
  1. `spi_cs_n` = 0 → `cs_s` = 0 sau 2 chu kỳ. `fst` = F_CMD.
  2. Mỗi sườn lên SCLK, sau sync2 và `sclk_d`, tạo ra `sclk_rise` (trễ 2–3 chu kỳ). Mỗi `sclk_rise`: `in_sr` dịch `mosi_s` vào, `bit_cnt` +1.
  3. Sườn lên thứ 8 (`cnt_next` = 8): `dp_cmd`. Lúc đó `cmd_rw` = 1, `cmd_err` = 0, `paddr` = 0x000. `fst` = F_PAD. `req_rd` = 0 vì `cmd_rd_nx` = 0.
  4. Sườn lên thứ 16: `fst` = F_DATA. Sườn lên thứ 48: `req_wr` = 1 (`spi2apb_ctrl.v:109`), `fst` = F_STAT.
  5. Chu kỳ sau `req_wr`:
     - `psel` = 1, `penable` = 0, `pwrite` = 1, `pstrb` = 4'hF, `pwdata` = `in_next` = 0x0000_0041. `ast` = A_SETUP.
     - Chu kỳ kế: `penable` = 1, `ast` = A_ACCESS. `wr_en` = 1, `pslverr` = 0, `dp_apb_end` = 1.
     - Sườn kế: `tx_data` = 0x41, `psel` = 0, `penable` = 0, `err_q` = 0.
  6. Sườn xuống sau sườn lên thứ 54 và 55: MISO bit 54 = `cmd_err` = 0, bit 55 = `err_q` = 0. Mọi bit MISO khác = 0 (`dp_miso_0`).
  7. Sườn lên thứ 56: `fst` = F_DONE.
  8. `spi_cs_n` = 1 → `cs_s` = 1: `fst` = F_CMD, `bit_cnt` = 0.
- `spi_miso` = `miso_q & ~spi_cs_n` (`spi2apb.v:67`).

### W9 — SPI đọc STAT: MOSI 04 00 00 00 00 00 00

- Cấu hình: rảnh, STAT = 0x01. Byte lệnh 0x04: `rw` = 0, a = 4, nên `paddr` = 0x010.
- Tín hiệu: nhóm 2.5 và nhóm 2.2 (`rd_en`, `rdata`, `prdata`).
- Sự kiện:
  1. Sườn lên thứ 8: `dp_cmd`, `cmd_ok_nx` = 1, `cmd_rd_nx` = 1, nên `req_rd` = 1 (`spi2apb_ctrl.v:108`). `paddr` = 0x010.
  2. Chu kỳ kế: `psel` = 1, `pwrite` = 0, `pstrb` = 0, `pwdata` = 0, `ast` = A_SETUP.
  3. Chu kỳ kế nữa: `penable` = 1, A_ACCESS. `rd_en` = 1, `prdata` = 0x0000_0001, `dp_apb_end` = 1.
  4. Sườn kế: `out_sr` = `prdata` (`spi2apb_dp.v:131-132`), `err_q` = 0. Giao dịch xong trước sườn lên thứ 9, rất xa bit 16.
  5. `fst` = F_DATA từ sườn lên thứ 16. Mỗi sườn xuống trong F_DATA (sau các sườn lên 16 … 47): `miso_q` = `out_sr[31]`, `out_sr` dịch trái (`spi2apb_dp.v:129-130, 143-144`).
  6. MISO: B0 = B1 = 0x00, B2–B5 = 00 00 00 01, B6 = {6'b0, `cmd_err` = 0, `pslverr` = 0} = 0x00.

---

## 4. Chỗ RTL khác docs

Chỉ ghi nhận, không sửa RTL hay docs.

| # | Tài liệu | Docs nói | RTL làm | Dòng RTL |
|---|---|---|---|---|
| D1 | `register_map.md` dòng 85 | `rts_n` "bằng 1 trong reset, sau đó `rts_n = rx_dis \| rx_done` (lấy từ flip-flop)" | `rts_n = rts_n_q \| rx_dis \| rx_done` là cổng OR tổ hợp của các flip-flop. Thêm `rts_n_q` = 1 trong reset, và trong 2 chu kỳ ngay sau lệnh ghi `soft_rst` (`rts_n_q <= srst_req | srst`). Docs không nhắc reset mềm | `uart_regs.v:259-268` |
| D2 | `register_map.md` dòng 78 (E3) | "Ghi TXDATA … khi `tx_done` = 0" | E3 cho TXDATA chỉ khi `pstrb[0]` = 1 (`sel_tx & strb[0]`). Ghi TXDATA với `pstrb[0]` = 0 lúc đang phát không lỗi | `uart_regs.v:86` |
| D3 | `register_map.md` dòng 79 (E4) | "Ghi CFG (byte 0) hoặc BAUD khi … đang bận" | BAUD chỉ lỗi khi có lane 0 hoặc lane 1 (`baud_lanes = strb[0] \| strb[1]`). Ghi BAUD với `pstrb` = 4'b1100 lúc bận không lỗi | `uart_regs.v:79, 87` |
| D4 | `register_map.md` dòng 80 (E5) | "Ghi BAUD với `div_int` = 0" | Kiểm `div_int_new` sau khi ghép lane mới với giá trị cũ, không kiểm `pwdata[11:0]` thô | `uart_regs.v:80-81, 88` |
| D5 | `register_map.md` dòng 84 | "Bộ phát chờ `cts_n` = 0 mới bắt đầu khung" | Xét `cts_s` (cts_n qua 2 flip-flop) và chỉ chuyển ở `tick`: start bit bắt đầu ở tick đầu tiên sau khi `cts_s` = 0, trễ tới 2 chu kỳ + 1 khoảng tick | `apb_uart_core.v:68`, `uart_tx_ctrl.v:61-62` |
| D6 | `register_map.md` dòng 31 (CTRL.soft_rst) | "Ghi 1 để đưa mọi thanh ghi về giá trị reset" | `srst` lên ở chu kỳ **sau** lệnh ghi và kéo dài 1 chu kỳ. Nó cũng xoá `uart_baud_gen` (`baud_clr = srst \| …`) và FSM TX/RX. Không xoá các sync2 (`sync2.v` không có soft reset) | `uart_regs.v:94, 100, 164-172`, `sync2.v:4` |
| D7 | `register_map.md` dòng 41 (STAT.rx_busy) | "Đang nhận một khung" | `busy` lên ở `dp_accept` (giữa start bit, sau khi kiểm lại), xuống khi `rx_valid` (ngay sau giữa stop bit cuối); không bao gồm nửa đầu start bit và nửa sau stop bit cuối | `uart_rx_dp.v:121-124` |
| D8 | `spi_protocol.md` dòng 7 | "Kéo `cs_n` lên 1 thì khung bị huỷ và bộ đếm bit về 0" | Huỷ khung dùng `cs_s` (qua sync2), nên `bit_cnt` về 0 và `fst` về F_CMD 2 chu kỳ sau chân. Chỉ MISO được che ngay bằng chân thô | `spi2apb_ctrl.v:57, 105`, `spi2apb.v:28, 67` |
| D9 | `spi_protocol.md` dòng 29-30 | Giao dịch APB phát "ngay sau sườn lên SCLK thứ 8 / thứ 48" | `sclk_rise` tính từ `sclk_s` (sau sync2) và `sclk_d`, nên `req_*` đến 2–3 chu kỳ sau sườn chân. `psel` lên chu kỳ kế, ACCESS ở chu kỳ sau nữa | `spi2apb_dp.v:49, 159-181`, `spi2apb_ctrl.v:107-109, 127-128` |
| D10 | `spi_protocol.md` dòng 24 | `paddr = {a[3:0], 2'b00}` | `paddr` 12 bit = `{6'd0, in_next[3:0], 2'b00}` (cùng giá trị, docs không nêu độ rộng) | `spi2apb_dp.v:223` |
| D11 | `spi_protocol.md` (không nêu) | — | Sau sườn lên thứ 56, FSM khung ở F_DONE và `shift_ok` = 0: mọi sườn SCLK thừa bị bỏ qua cho tới khi `cs_n` lên | `spi2apb_ctrl.v:89-90, 102` |
| D12 | `testplan.md` dòng 174 | "Phần này (SPI) hiện **chưa có trong hồi quy của repo**" | Mục 9 của chính testplan liệt kê suite `spi`, và repo có `dv/tb/spi/*`, `dv/files_spi.f` (mâu thuẫn trong docs, không liên quan RTL) | — |

Ngoài các dòng trên, giá trị reset, bảng bit CFG/STAT/IER, công thức `irq` và điều kiện E1 trong docs khớp với RTL (`uart_regs.v:44-62, 67, 84, 251-253, 271`).

---

## 5. Kiểm chứng FSM bằng Yosys

Chạy ở thư mục gốc repo, Yosys 0.71 (`yowasp-yosys` 0.71.0.0.post1285), mỗi module một lệnh:

```
yowasp-yosys -p "read_verilog rtl/uart_tx_ctrl.v; proc; opt; fsm_detect; fsm_extract; fsm_info"
yowasp-yosys -p "read_verilog rtl/uart_rx_ctrl.v; proc; opt; fsm_detect; fsm_extract; fsm_info"
yowasp-yosys -p "read_verilog rtl/spi2apb_ctrl.v; proc; opt; fsm_detect; fsm_extract; fsm_info"
```

Mã state Yosys in ra là nhị phân MSB trước, khớp với localparam (ví dụ `3'101` = 3'd5).

| FSM | Thanh ghi | Yosys tìm thấy | Số state (Yosys / mục 1) | State reset (Yosys / mục 1) | Kết luận |
|---|---|---|---|---|---|
| uart_tx_ctrl | `state` | Có (`Found FSM state register uart_tx_ctrl.state`) | 7 / 7 | `3'000` = S_IDLE / S_IDLE | Khớp |
| uart_rx_ctrl | `state` | Có (`Found FSM state register uart_rx_ctrl.state`) | 6 / 6 | `3'000` = S_IDLE / S_IDLE | Khớp |
| spi2apb_ctrl | `ast` | Có (`Found FSM state register spi2apb_ctrl.ast`) | 3 / 3 | `2'00` = A_IDLE / A_IDLE | Khớp |
| spi2apb_ctrl | `fst` | Không | — / 5 | — / F_CMD | Không tách được, đối chiếu tay |

### 5.1 Đối chiếu cạnh

Bảng chuyển trạng thái của `fsm_extract` được so với bảng mục 1, cạnh theo cạnh:

- **uart_tx_ctrl** (23 dòng chuyển):
  - `srst` = 1 → `3'000` từ cả 7 state.
  - S_IDLE → S_WAIT khi `start`.
  - S_WAIT → S_START qua một so sánh tổ hợp mà Yosys đặt tên `$procmux$136_CMP`, tương ứng `tick && !cts_s`.
  - S_START → S_DATA khi `bit_end`.
  - S_DATA → S_PAR hoặc S_STOP1 theo `parity_en`, khi `$procmux$109_CMP` (`bit_end && last_bit`).
  - S_PAR → S_STOP1 khi `bit_end`.
  - S_STOP1 → S_STOP2 khi `stop_bits` = 1, → S_IDLE khi `stop_bits` = 0.
  - S_STOP2 → S_IDLE khi `bit_end`.
  - Khớp mục 1.1.
- **uart_rx_ctrl** (21 dòng chuyển):
  - `run` = 0 → `3'000` từ cả 6 state.
  - S_IDLE → S_START khi `$procmux$164_CMP` (`tick && !rx_s && armed`).
  - S_START → S_IDLE khi `$procmux$137_CMP` (`samp && rx_s`), ưu tiên trước `bit_end` → S_DATA.
  - S_DATA → S_PAR hoặc S_STOP1 theo `parity_en`.
  - S_PAR → S_STOP1 khi `bit_end`.
  - S_STOP1 → S_IDLE khi `$procmux$73_CMP` (`samp && !stop_bits`), ưu tiên trước `bit_end` → S_STOP2.
  - S_STOP2 → S_IDLE khi `samp`.
  - Khớp mục 1.2.
- **ast** (7 dòng chuyển):
  - `$procmux$56_CMP` (`req_rd || req_wr`) = 1 → `2'01` = A_SETUP từ cả 3 state.
  - A_SETUP → A_ACCESS khi không có yêu cầu.
  - A_ACCESS → A_IDLE khi `pready`, giữ khi `!pready`.
  - A_IDLE giữ.
  - Khớp mục 1.4.
- **fst**:
  - Log `fsm_detect` chỉ báo `ast`.
  - Trước đó, `opt` đã gắn enable vào thanh ghi `fst` (`Adding EN signal on $procdff$156 ($adff) … Q = \fst`), nên `fst` thành một flip-flop có enable (enable ứng với `cs_s | sclk_rise`, vì nhánh còn lại giữ nguyên `fst`).
  - Lý do có thể là `fsm_detect` mặc định không nhận dạng thanh ghi dạng này. Log không ghi lý do loại.
  - Đối chiếu tay với `spi2apb_ctrl.v:48-99`:
    - Có 5 state (F_CMD, F_PAD, F_DATA, F_STAT, F_DONE), reset F_CMD (`spi2apb_ctrl.v:50`).
    - Cạnh ép `cs_s` → F_CMD.
    - Các cạnh tiến khi `sclk_rise` và `cnt_next` = 8 / 16 / 48 / 56.
    - F_DONE giữ.
    - Khớp mục 1.3.

### 5.2 Thay đổi bảng mục 1

Không có chỗ lệch, mục 1 giữ nguyên.

Mã `default` trong mỗi `case` không xuất hiện trong bảng của Yosys (Yosys chỉ liệt kê mã tới được). Đây là đúng với ghi chú "không tới được" ở mục 1.
