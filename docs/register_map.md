# Register map

Giao tiếp APB4, `pready` luôn bằng 1 (không có wait state). Thanh ghi 32 bit, địa chỉ căn theo word.

| Offset | Tên    | Truy cập | Reset    | Mô tả |
|--------|--------|----------|----------|-------|
| `0x00` | TXDATA | R/W      | `0x00`   | Byte cần phát `[7:0]` |
| `0x04` | RXDATA | R        | `0x00`   | Byte nhận được `[7:0]`; các bit `[7:N]` = 0. Đọc thanh ghi này xoá `rx_done`, `parity_err`, `frame_err`, `overrun` |
| `0x08` | CFG    | R/W      | `0x00`   | Cấu hình khung truyền |
| `0x0C` | CTRL   | W        | —        | Lệnh điều khiển; đọc luôn trả về 0 |
| `0x10` | STAT   | R        | `0x01`   | Trạng thái |
| `0x14` | BAUD   | R/W      | `0x900D` | Hệ số chia baud |
| `0x18` | IER    | R/W      | `0x0`    | Cho phép ngắt |

## CFG (`0x08`)

| Bit | Tên         | Mô tả |
|-----|-------------|-------|
| 1:0 | data_bits   | `00`: 5 bit, `01`: 6 bit, `10`: 7 bit, `11`: 8 bit |
| 2   | stop_bits   | `0`: 1 stop bit, `1`: 2 stop bit |
| 3   | parity_en   | `1`: có bit parity |
| 4   | parity_type | `1`: parity chẵn, `0`: parity lẻ |
| 5   | tx_dis      | `1`: tắt bộ phát (bỏ qua `start_tx`) |
| 6   | rx_dis      | `1`: tắt bộ thu |

## CTRL (`0x0C`)

| Bit | Tên      | Mô tả |
|-----|----------|-------|
| 0   | start_tx | Ghi `1` để bắt đầu phát TXDATA (cần `pstrb[0]`) |
| 8   | soft_rst | Ghi `1` để đưa mọi thanh ghi về giá trị reset (cần `pstrb[1]`); khi đó `start_tx` bị bỏ qua |

## STAT (`0x10`)

| Bit | Tên        | Mô tả |
|-----|------------|-------|
| 0   | tx_done    | `1`: bộ phát rảnh |
| 1   | rx_done    | `1`: có byte mới trong RXDATA |
| 2   | parity_err | Lỗi parity của byte trong RXDATA |
| 3   | rx_busy    | Đang nhận một khung |
| 4   | tx_dis     | Bản sao `CFG.tx_dis` |
| 5   | rx_dis     | Bản sao `CFG.rx_dis` |
| 6   | frame_err  | Stop bit sai |
| 7   | overrun    | Có byte mới đến khi `rx_done` vẫn bằng 1; RXDATA giữ byte cũ |

## BAUD (`0x14`)

| Bit   | Tên      | Mô tả |
|-------|----------|-------|
| 11:0  | div_int  | Phần nguyên của hệ số chia D, phải khác 0 |
| 15:12 | div_frac | Phần lẻ, đơn vị 1/16 |

```
D        = div_int + div_frac / 16
baudrate = f_pclk / (16 * D)
```

Giá trị reset `0x900D` cho D = 13 + 9/16 = 13.5625, tức 16·D = 217 chu kỳ pclk mỗi bit (≈ 115200 baud với pclk 25 MHz).

## IER (`0x18`)

| Bit | Tên        | Mô tả |
|-----|------------|-------|
| 0   | tx_done_ie | Ngắt khi `tx_done = 1` |
| 1   | rx_done_ie | Ngắt khi `rx_done = 1` |
| 2   | err_ie     | Ngắt khi có `parity_err`, `frame_err` hoặc `overrun` |

`irq` là tín hiệu mức, lấy từ flip-flop (trễ 1 chu kỳ pclk).

## Lỗi `pslverr`

Một lệnh ghi bị báo `pslverr` sẽ không thay đổi thanh ghi nào.

| Mã | Điều kiện |
|----|-----------|
| E1 | Địa chỉ không hợp lệ: `paddr[11:5] != 0`, không căn word, hoặc offset `0x1C` |
| E2 | Ghi vào thanh ghi chỉ đọc (RXDATA, STAT) |
| E3 | Khi `tx_done = 0`: ghi TXDATA với `pstrb[0] = 1`, hoặc ghi CTRL với `start_tx = 1` (trừ khi có `soft_rst`) |
| E4 | Ghi CFG (byte 0) hoặc BAUD khi bộ phát hay bộ thu đang bận |
| E5 | Ghi BAUD với `div_int = 0` |

## Bắt tay phần cứng

- `cts_n`: chỉ được xét trước start bit. Bộ phát chờ `cts_n = 0` mới bắt đầu khung.
- `rts_n`: bằng 1 trong reset và trong 2 chu kỳ của soft reset; ngoài ra `rts_n = rx_dis | rx_done`, tổ hợp, cùng chu kỳ với STAT.
