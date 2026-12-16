# APB UART với cầu SPI → APB

Khối UART giao tiếp qua bus APB4, viết bằng Verilog theo đặc tả APB-UART 1.1 (ET4030). Kèm theo là một cầu SPI → APB để điều khiển UART từ bên ngoài chip, và một wrapper cho Tiny Tapeout.

## Tính năng

- Giao tiếp slave APB4, không có wait state, báo lỗi `pslverr` cho 5 trường hợp (E1–E5)
- Khung truyền: 5–8 bit dữ liệu, 1 hoặc 2 stop bit, parity chẵn/lẻ/không
- Bộ chia baud phân số `D = div_int + div_frac/16`, lấy mẫu 16 lần mỗi bit
- Bộ thu lấy mẫu giữa bit, phát hiện lỗi parity, lỗi khung và overrun
- Bắt tay phần cứng `cts_n` / `rts_n`
- Ngắt `irq` có thể bật riêng cho TX xong, RX xong và lỗi
- Soft reset qua thanh ghi CTRL
- Một clock duy nhất (`pclk`), reset `presetn` không đồng bộ cho mọi flip-flop, mọi khối con dùng xung cho phép `tick`

## Sơ đồ khối

```
                         tt_um_hust_apb_uart
 ┌──────────────────────────────────────────────────────────────────────┐
 │ spi2apb                          apb_uart_core                       │
 │ ┌──────────────────┐   APB4    ┌────────────────────────────────────┐│
 │ │ sync2 ×3         │──────────▶│ apb_slave ──▶ uart_regs            ││
 │ │ spi2apb_ctrl     │◀──────────│ (tổ hợp)  ◀── (thanh ghi, E1–E5,   ││
 │ │ spi2apb_dp       │           │               cờ, irq, rts_n)      ││
 │ └──────────────────┘           │     │ cfg, tx_data, start, srst    ││
 │  ▲   ▲    ▲     │              │     ▼                              ││
 │  cs sclk mosi  miso            │ uart_baud_gen ──tick──┬──────┐     ││
 │                                │                       ▼      ▼     ││
 │                                │ uart_tx (ctrl + dp)  uart_rx (ctrl ││
 │                                │       │                 + dp) ▲    ││
 │                                │       │   sync2 ──cts_s       │    ││
 │                                │       │   sync2 ──rx_s ───────┘    ││
 │                                └───────│──────▲──────▲─────────────┘│
 └────────────────────────────────────────│──────│──────│──────────────┘
                                          tx   cts_n    rx
```

`apb_uart` là module có tên và cổng đúng theo đặc tả (mục 2). Nó chỉ bọc `apb_uart_core` và bỏ đi các cổng trạng thái phụ dùng cho wrapper TT.

Lõi phát, lõi thu và `spi2apb` viết theo FSMD: controller (FSM) phát các lệnh `dp_*` rộng 1 chu kỳ, datapath chứa bộ đếm và thanh ghi, chỉ đổi khi có lệnh. Bộ đồng bộ `sync2` đặt riêng ở biên vào, không thuộc datapath.

| Controller | Trạng thái |
|------------|------------|
| `uart_tx_ctrl` | IDLE → WAIT (chờ `cts_n` = 0) → START → DATA → [PAR] → STOP1 → [STOP2] → IDLE |
| `uart_rx_ctrl` | IDLE → START (kiểm tra lại ở tick 8) → DATA → [PAR] → STOP1 → [STOP2] → IDLE; về IDLE ngay sau khi lấy mẫu stop bit cuối |
| `spi2apb_ctrl` | Khung SPI: CMD → PAD → DATA → STAT → DONE, suy ra từ `bit_cnt` (`cs_n` = 1 → CMD). APB master: IDLE → SETUP → ACCESS → IDLE, mã bằng `{psel, penable}` |

`apb_slave` không có FSM vì `pready` = 1 (không có wait state).

Quy tắc viết RTL: không gán mặc định ở đầu khối `always`; mọi `if` có `else`; mọi `case` có `default`; mỗi `always @(*)` chỉ gán một tín hiệu; lệnh `dp_*` viết bằng `assign`.

## Cấu trúc thư mục

```
rtl/        mã RTL, mỗi module một file
tb/         testbench
sim/        Makefile và filelist.f cho mô phỏng
docs/       tài liệu chi tiết (register map, giao thức SPI)
syn/        tổng hợp Yosys và STA trước layout cho apb_uart
pd/         kết quả RTL → GDS của wrapper Tiny Tapeout (sky130, 1×1)
```

| File | Mô tả |
|------|-------|
| [rtl/sync2.v](rtl/sync2.v) | Đồng bộ 2 flip-flop cho đầu vào không đồng bộ |
| [rtl/uart_baud_gen.v](rtl/uart_baud_gen.v) | Bộ chia baud phân số, phát xung `tick` (16 tick/bit) |
| [rtl/uart_tx_ctrl.v](rtl/uart_tx_ctrl.v) | Controller bộ phát |
| [rtl/uart_tx_dp.v](rtl/uart_tx_dp.v) | Datapath bộ phát: đếm tick, đếm bit, chọn bit từ TXDATA, parity, `tx`, `tx_done` |
| [rtl/uart_tx.v](rtl/uart_tx.v) | Bộ phát = controller + datapath |
| [rtl/uart_rx_ctrl.v](rtl/uart_rx_ctrl.v) | Controller bộ thu |
| [rtl/uart_rx_dp.v](rtl/uart_rx_dp.v) | Datapath bộ thu: đếm tick, đếm bit, parity, dữ liệu, cờ lỗi |
| [rtl/uart_rx.v](rtl/uart_rx.v) | Bộ thu = controller + datapath; lấy mẫu tại tick 8, kiểm tra mọi stop bit |
| [rtl/apb_slave.v](rtl/apb_slave.v) | Giao tiếp APB4: xung đọc/ghi, `pready`, `pslverr`, `prdata` |
| [rtl/uart_regs.v](rtl/uart_regs.v) | 7 thanh ghi, giải mã địa chỉ, E1–E5, cờ RX, soft reset, `irq`, `rts_n` |
| [rtl/apb_uart_core.v](rtl/apb_uart_core.v) | Nối `apb_slave`, `uart_regs`, `sync2`, baud, TX, RX |
| [rtl/apb_uart.v](rtl/apb_uart.v) | Top-level theo đặc tả |
| [rtl/spi2apb_ctrl.v](rtl/spi2apb_ctrl.v) | Controller cầu SPI → APB: FSM khung SPI và FSM APB master |
| [rtl/spi2apb_dp.v](rtl/spi2apb_dp.v) | Datapath cầu SPI → APB: phát hiện sườn SCLK, một thanh ghi dịch dùng chung MOSI/MISO/pwdata, thanh ghi APB |
| [rtl/spi2apb.v](rtl/spi2apb.v) | SPI mode 0 slave, khung 56 bit → một giao dịch APB |
| [rtl/tt_um_hust_apb_uart.v](rtl/tt_um_hust_apb_uart.v) | Wrapper Tiny Tapeout |

## Register map

| Offset | Tên    | Truy cập | Mô tả |
|--------|--------|----------|-------|
| `0x00` | TXDATA | R/W | Byte cần phát |
| `0x04` | RXDATA | R   | Byte nhận được; đọc sẽ xoá cờ RX |
| `0x08` | CFG    | R/W | data_bits, stop_bits, parity, tx_dis, rx_dis |
| `0x0C` | CTRL   | W   | start_tx, soft_rst |
| `0x10` | STAT   | R   | tx_done, rx_done, các cờ lỗi, rx_busy |
| `0x14` | BAUD   | R/W | div_int `[11:0]`, div_frac `[15:12]` |
| `0x18` | IER    | R/W | Cho phép ngắt |

Chi tiết từng bit và các điều kiện lỗi xem tại [docs/register_map.md](docs/register_map.md). Định dạng khung SPI xem tại [docs/spi_protocol.md](docs/spi_protocol.md).

## Pinout (Tiny Tapeout)

| Chân        | Hướng | Tín hiệu |
|-------------|-------|----------|
| `ui_in[0]`  | in    | `rx` |
| `ui_in[1]`  | in    | `cts_n` |
| `ui_in[2]`  | in    | `spi_cs_n` |
| `ui_in[3]`  | in    | `spi_sclk` |
| `ui_in[4]`  | in    | `spi_mosi` |
| `uo_out[0]` | out   | `tx` |
| `uo_out[1]` | out   | `rts_n` |
| `uo_out[2]` | out   | `spi_miso` |
| `uo_out[3]` | out   | `tx_done` |
| `uo_out[4]` | out   | `rx_done` |
| `uo_out[5]` | out   | `parity_err` |
| `uo_out[6]` | out   | `irq` |
| `uo_out[7]` | out   | không dùng (0) |

`uio` không dùng.

## Lint và mô phỏng

Lint bằng Verilator:

```sh
verilator --lint-only -Wall --top-module apb_uart -f sim/filelist.f
verilator --lint-only -Wall --top-module tt_um_hust_apb_uart -f sim/filelist.f
```

Biên dịch bằng Icarus Verilog hoặc Questa:

```sh
iverilog -g2012 -c sim/filelist.f
vlog -f sim/filelist.f
```

### Testbench của giảng viên (`apb-uart-sinh-vien/public-tests/`) trên Questa Starter

RTL hiện tại qua toàn bộ 20 test công khai (P1.1 đến P7.1) với 3 seed 1, 7 và 2026, **PASS 60/60**. Các lần chạy dùng Questa Altera Starter FPGA Edition 2025.2, là bản miễn phí, chạy bằng `make regress` trong `public-tests/`.

Testbench của giảng viên viết cho Questa bản đầy đủ. Trên bản Starter có ba chỗ không chạy được, nên đã sửa `Makefile` và `tb/coverage.sv`:

- **Covergroup cần license `svverification`, bản Starter không có nên vsim dừng.** Makefile tự nhận bản Starter (`vsim -version` có chữ "Starter") và biên dịch với `+define+NO_COVERGROUP`. Khi đó `coverage.sv` thay covergroup bằng bộ đếm thường nhưng giữ nguyên các hàm `sample_*()`. Không test nào đọc kết quả covergroup, nên tiêu chí PASS/FAIL không đổi. Trên Questa bản đầy đủ, covergroup vẫn chạy như cũ.
- **Trên Windows, vlog báo lỗi `mkstemp C:/WINDOWS/questatmp`.** Makefile export TMP/TEMP dạng `C:/...` để sửa lỗi này.
- **RTL ở chỗ khác với testbench gốc.** Makefile lấy RTL từ `../../rtl` và bỏ `spi2apb*`, `tt_um_*`, vì hai phần này không thuộc `apb_uart`.

Questa còn không mở được đường dẫn có ký tự Unicode. Hai lần chạy đầu phải ánh xạ repo sang ổ ảo `Q:` bằng `subst`. Sau khi thư mục `Đại học` được đổi tên thành `University`, regression chạy thẳng từ thư mục gốc, kể cả khi đường dẫn còn dấu cách (`Digital Design`).

Với mỗi seed, `make regress` chạy lần lượt các test trong `suites/public.txt`, mỗi test có thư mục `run_<test>_<seed>/` riêng. Một test được tính là PASS khi đạt đủ ba điều kiện:

- vlog biên dịch testbench cùng RTL mà không có Warning hay Error.
- vsim trả về mã 0.
- `sim.log` có dòng `PASS <test>` và không có dòng `FAIL`, `** Error` hay `** Fatal`.

| Ngày | Cách chạy | Kết quả | Thời gian |
|---|---|---|---|
| 15/12/2026 | qua ổ `Q:` | PASS 60/60 | ~23 phút |
| 16/12/2026 | qua ổ `Q:` | PASS 60/60 | 813 s |
| 16/12/2026 (đêm) | trực tiếp, không `subst` | PASS 60/60 | 995 s |

Lần chạy cuối thực hiện 1.697.109 phép kiểm tra, 0 lỗi. Log nằm ở `regress_public.log`, bảng tổng hợp ở `run_regress_20261216_235204_public/summary.csv`.

Ngày 15/12/2026 đã chạy thử trên module stub rỗng: các test đều FAIL và assertion `ap_pready_const` báo lỗi. Vậy các assertion SVA vẫn hoạt động trên bản Starter. Bộ test ẩn H (`hidden-enc`) chưa chạy trên bản Starter.

#### Hướng dẫn chạy

Cần có:

- Questa (bản Starter hoặc bản đầy đủ), với `vsim` và `vlog` trong PATH. Ví dụ với bản Altera: `C:\altera_lite\25.1std\questa_fse\win64`.
- `make` và bash. Trên Windows có thể dùng MSYS2: thêm `C:\msys64\usr\bin` vào PATH.
- Đường dẫn tới repo không chứa ký tự có dấu. Dấu cách thì không sao.

Mọi lệnh đều chạy trong `apb-uart-sinh-vien/public-tests/`. Makefile tự nhận bản Starter, nên không cần truyền thêm cờ nào.

```sh
cd apb-uart-sinh-vien/public-tests

# Chạy cả bộ test công khai với 3 seed, khoảng 15-25 phút
make regress SUITE=public SEEDS="1 7 2026"

# Chạy một test với một seed, log ở run_P1.1_1/
make sim TEST=P1.1 SEED=1

# Kiểm tra testbench: trên module rỗng thì mọi test phải FAIL
make regress RTL=tb/stub/apb_uart.v

# Xoá các thư mục run_* và file tạm
make clean
```

Muốn đọc kết quả thì xem các file sau:

- **Dòng cuối trong output của `make regress`:** in `PASS=<n> FAIL=<m>` và đường dẫn tới `run_regress_<thời gian>_<suite>/summary.csv`. Mỗi test là một dòng trong file này, gồm các cột `test, seed, checks, errors, result, seconds`.
- **Khi một test FAIL:** lỗi biên dịch nằm ở `run_<test>_<seed>/vlog.log`, lỗi mô phỏng nằm ở `run_<test>_<seed>/sim.log`.
- **Thêm `STOP_ON_FAIL=1`** nếu muốn regression dừng ngay ở test FAIL đầu tiên.

Nếu đường dẫn có ký tự có dấu và không đổi tên được thì ánh xạ repo sang ổ ảo trong PowerShell hoặc cmd, rồi chạy từ ổ đó:

```bat
subst Q: "<thư mục repo>"
cd /d Q:\apb-uart-sinh-vien\public-tests
make regress SUITE=public SEEDS="1 7 2026"
subst Q: /D
```

## Physical design (Tiny Tapeout)

`tt_um_hust_apb_uart` đã harden xong trên sky130, ô 1×1, 25 MHz: setup và hold đạt ở cả 9 corner, DRC = 0, LVS khớp, antenna = 0, test RTL và gate-level đều qua. Số liệu chi tiết, báo cáo và GDS ở [pd/README.md](pd/README.md).

## Cách hiểu đặc tả ở các điểm chưa rõ

- `rts_n = 1` trong reset, sau đó `rts_n = rx_dis | rx_done` (lấy từ thanh ghi, trễ 1 chu kỳ).
- Ghi CTRL có `soft_rst = 1` không bao giờ báo `pslverr` (bỏ qua E3), và `start_tx` bị bỏ qua.
- E3 cho TXDATA: mọi lệnh ghi TXDATA khi `tx_done = 0` đều lỗi, bất kể `pstrb`.
- `soft_rst` đưa **mọi** thanh ghi (kể cả TXDATA, RXDATA, các cờ STAT) về giá trị reset.
- `start_tx` khi `CFG.tx_dis = 1` bị bỏ qua, `tx_done` giữ 1.
- Đọc RXDATA cùng chu kỳ với lúc một ký tự mới hoàn tất: ký tự mới được nhận, không báo overrun.
- Bộ thu lấy mẫu mọi stop bit (stop thứ nhất của khung 2 stop đếm đủ 16 tick) và về IDLE ngay sau khi lấy mẫu stop bit cuối, để không lỡ start bit của khung kế khi bên phát nhanh hơn (đặc tả 1.1 mục 6.2).

## License

Chưa chọn.
