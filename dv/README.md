# Bộ test của đội (suite `doi`)

39 test D1.01–D7.02, xếp theo 7 nhóm G1–G7 trong testplan. Các test dùng chung khung testbench `public-tests/` của giảng viên (ApbMaster, RegModel, UartExtTx/Rx, Scoreboard, `h_lib`). Thư mục này chỉ thêm file vào khung, không sửa file nào của khung.

| Nhóm | Test | Nội dung |
|------|------|----------|
| G1 | D1.01–D1.04 | reset, 500 giao dịch ngẫu nhiên, mọi tổ hợp pstrb, bit rfu, presetn giữa khung TX/RX, bit của CTRL |
| G2 | D2.01–D2.04 | E1, E2 với mọi pstrb; ma trận E3, E4 khi đang phát và khi đang thu; E5 sau khi ghép lane |
| G3 | D3.01–D3.10 | TX: 24 dạng khung × 7 tốc độ (D3.10: 3 tốc độ cộng điểm), thời điểm tx_done, cts_n, tx_dis |
| G4 | D4.01–D4.12 | RX: 24 dạng × 7 tốc độ × δ ∈ {−2 %, 0, +2 %}, thời điểm rx_done/rx_busy, xung nhiễu, cờ lỗi, rx_dis, đường giữ 0 |
| G5 | D5.01–D5.02 | overrun ở 24 dạng khung, chân rts_n |
| G6 | D6.01–D6.05 | irq theo IER, soft_rst giữa khung TX/RX, soft_rst cùng start_tx |
| G7 | D7.01–D7.02 | song công 1 000 ký tự, cấu hình ngẫu nhiên, 10 % khung RX bị tiêm lỗi |

## Cách chạy

Chép nội dung `dv/` đè lên thư mục `public-tests/` của giảng viên (chỉ có file mới, không có file nào bị ghi đè). Đặt `rtl/` cạnh `public-tests/`, rồi chạy:

```bash
cp -r dv/tb dv/suites dv/files_doi.f public-tests/
cd public-tests
make regress SUITE=doi FILES_F=files_doi.f SEEDS="1 7 2026"
make sim TEST=D4.09 FILES_F=files_doi.f            # chạy một test
```

| File | Vai trò |
|------|---------|
| `tb/tests_pkg_doi.sv` | bản sao `tb/tests_pkg.sv`, thêm các dòng include `doi/*.sv` và mã D* vào `run_test()`; giữ nguyên 20 test P |
| `tb/doi/t_d0_lib.sv` | tiện ích riêng: chờ chu kỳ, lái rx, khung có xung nhiễu giữa bit, đếm sườn xuống trên tx |
| `tb/doi/t_d1.sv` … `t_d7.sv` | thân test của từng nhóm |
| `files_doi.f` | như `files.f` nhưng trỏ tới `tests_pkg_doi.sv` |
| `suites/doi.txt` | 39 mã test |

## Kết quả

Questa Sim-64 10.7c, RTL ở commit có file này:

| Suite | Seed | Kết quả |
|-------|------|---------|
| doi (39 test) | 1, 7, 2026 | 117/117 PASS |
| public (20 test P) | 1, 7, 2026 | 60/60 PASS |

D1.03 phát hiện lỗi bộ đồng bộ `rx` reset về 1, khiến bộ thu nhận khung rác khi presetn thả ra giữa khung. Lỗi này đã được sửa trong `rtl/apb_uart_core.v`.
