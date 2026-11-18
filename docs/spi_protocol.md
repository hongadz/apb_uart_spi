# Giao thức SPI → APB

Module `spi2apb` là một SPI slave chạy mode 0 (CPOL = 0, CPHA = 0). Mỗi khung SPI dài đúng 56 bit (7 byte), truyền MSB trước, và tạo ra một giao dịch APB.

- `cs_n`, `sclk` và `mosi` đều đi qua 2 flip-flop đồng bộ trong miền `pclk`, nên **f_SCLK ≤ f_pclk / 10**.
- Slave lấy mẫu MOSI ở sườn lên SCLK, đổi MISO ở sườn xuống.
- Kéo `cs_n` lên 1 thì khung bị huỷ và bộ đếm bit về 0. MISO = 0 ngay khi `cs_n` = 1 (che bằng chân `cs_n` thô, không chờ qua bộ đồng bộ).
- Giao dịch APB đã phát vẫn chạy hết khi `cs_n` lên: lệnh đọc đã qua bit 8 vẫn có tác dụng phụ (đọc RXDATA xoá cờ); lệnh ghi chưa tới bit 48 không có tác dụng.

## Định dạng khung

| Byte | MOSI (master → slave)       | MISO (slave → master)          |
|------|-----------------------------|--------------------------------|
| B0   | cmd = `{rw, 3'b000, a[3:0]}` | `0x00`                         |
| B1   | `0x00`                      | `0x00`                         |
| B2   | pwdata[31:24]               | prdata[31:24] (khi đọc)        |
| B3   | pwdata[23:16]               | prdata[23:16]                  |
| B4   | pwdata[15:8]                | prdata[15:8]                   |
| B5   | pwdata[7:0]                 | prdata[7:0]                    |
| B6   | `0x00`                      | `{6'b0, cmd_err, pslverr}`     |

Byte lệnh:
- `rw`: `1` là ghi, `0` là đọc.
- `a[3:0]`: chỉ số thanh ghi, `paddr = {a[3:0], 2'b00}` (ví dụ `a = 4` là STAT tại `0x10`).
- Bit `[6:4]` phải bằng `000`. Nếu khác thì `cmd_err = 1` và không có giao dịch APB nào được phát.

## Thời điểm giao dịch APB

- **Đọc:** giao dịch APB được phát ngay sau sườn lên SCLK thứ 8, tức là khi đã nhận đủ byte lệnh. Byte B1 cho slave thời gian lấy `prdata` trước khi đẩy ra ở B2–B5.
- **Ghi:** giao dịch APB được phát sau sườn lên SCLK thứ 48, khi đã nhận đủ B2–B5, với `pstrb = 4'hF`.

Kết quả `pslverr` của giao dịch được trả về ở bit cuối của B6.

## Ví dụ

Ghi `0x00000041` vào TXDATA (`0x00`):

```
MOSI: 80 00 00 00 00 41 00
```

Đọc STAT (`0x10`):

```
MOSI: 04 00 00 00 00 00 00
MISO: 00 00 00 00 00 xx 0p      (xx = giá trị STAT, p = pslverr)
```
