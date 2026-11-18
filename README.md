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
- Một clock duy nhất (`pclk`), reset không đồng bộ, mọi khối con dùng xung cho phép `tick`

## Sơ đồ khối

```
                 tt_um_hust_apb_uart
 ┌─────────────────────────────────────────────────────────┐
 │                                apb_uart_core            │
 │  ┌─────────┐   APB4   ┌───────────────────────────────┐ │
 │  │ spi2apb │─────────▶│ thanh ghi + pslverr + irq     │ │
 │  │ (slave) │◀─────────│   ┌─────────────┐             │ │
 │  └─────────┘          │   │uart_baud_gen│──tick──┐    │ │
 │   ▲  ▲  ▲  │          │   └─────────────┘        ▼    │ │
 │  cs sclk mosi miso    │   ┌──────────┐    ┌─────────┐ │ │
 │                       │   │ uart_tx  │    │ uart_rx │ │ │
 │                       │   └──────────┘    └─────────┘ │ │
 │                       └──────│───────────────▲────────┘ │
 └──────────────────────────────│───────────────│──────────┘
                                tx              rx
```

`apb_uart` là module có tên và cổng đúng theo đặc tả (mục 2). Nó chỉ bọc `apb_uart_core` và bỏ đi các cổng trạng thái phụ dùng cho wrapper TT.

## Cấu trúc thư mục

```
rtl/        mã RTL, mỗi module một file
tb/         testbench
sim/        Makefile và filelist.f cho mô phỏng
docs/       tài liệu chi tiết (register map, giao thức SPI)
```

| File | Mô tả |
|------|-------|
| [rtl/uart_sync2.v](rtl/uart_sync2.v) | Đồng bộ 2 flip-flop cho đầu vào không đồng bộ |
| [rtl/uart_baud_gen.v](rtl/uart_baud_gen.v) | Bộ chia baud phân số, phát xung `tick` (16 tick/bit) |
| [rtl/uart_tx.v](rtl/uart_tx.v) | Bộ phát, FSM IDLE → WAIT_CTS → START → DATA → PARITY → STOP |
| [rtl/uart_rx.v](rtl/uart_rx.v) | Bộ thu, lấy mẫu tại tick 8, kiểm tra mọi stop bit |
| [rtl/apb_uart_core.v](rtl/apb_uart_core.v) | Giao tiếp APB4, thanh ghi, `pslverr`, `irq`, soft reset |
| [rtl/apb_uart.v](rtl/apb_uart.v) | Top-level theo đặc tả |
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

Testbench và Makefile mô phỏng chưa có.

## Cách hiểu đặc tả ở các điểm chưa rõ

- `rts_n = 1` trong reset, sau đó `rts_n = rx_dis | rx_done` (lấy từ thanh ghi, trễ 1 chu kỳ).
- Ghi CTRL có `soft_rst = 1` không bao giờ báo `pslverr` (bỏ qua E3), và `start_tx` bị bỏ qua.
- E3 cho TXDATA: mọi lệnh ghi TXDATA khi `tx_done = 0` đều lỗi, bất kể `pstrb`.
- `soft_rst` đưa **mọi** thanh ghi (kể cả TXDATA, RXDATA, các cờ STAT) về giá trị reset.
- `start_tx` khi `CFG.tx_dis = 1` bị bỏ qua, `tx_done` giữ 1.
- Đọc RXDATA cùng chu kỳ với lúc một ký tự mới hoàn tất: ký tự mới được nhận, không báo overrun.

## License

Chưa chọn.
