# Kết quả mô phỏng (bước 6, mục E5 của báo cáo)

Sản phẩm bước 6 của `apb-uart-sinh-vien/HD-testplan-testbench.html`: bảng kết quả mô phỏng gồm mã test, seed, PASS/FAIL, đường dẫn `sim.log`, phiên bản Questa và ngày chạy.

- **Phiên bản Questa:** Questa Altera Starter FPGA Edition-64 2025.2 (vsim 2025.05, bản win64 ngày 31/5/2025), chạy trên Windows 11.
- **RTL:** các tệp trong `rtl/`, lần sửa cuối ở commit `6e83172`. Suite `spi` dùng đủ 16 tệp; các suite khác chỉ dùng 12 tệp của `apb_uart`, bỏ `spi2apb*` và `tt_um_*`.
- **Tiêu chí PASS** (Makefile của khung): vlog không có Warning hay Error, vsim trả mã 0, và `sim.log` có dòng `PASS <test>` mà không có `FAIL`, `** Error` hay `** Fatal`.
- **Đường dẫn `sim.log`:**
  - Bộ của giảng viên nằm trong `apb-uart-sinh-vien/public-tests/`.
  - Bộ của đội được chạy trên một bản sao của `public-tests/`. Log của chúng đã chép về `apb-uart-sinh-vien/public-tests/run_team_suites/logs/`.
  - Cả hai chỗ đều thuộc `.gitignore`, nên chỉ có trên máy đã chạy. Bản `summary.csv` của mọi bộ được lưu trong repo, ở `docs/results/`.
- **Cột sim.log:** chỉ ghi log của seed đầu tiên. Seed khác thì thay số seed trong tên thư mục, ví dụ `run_P1.1_7/sim.log`.

## Tổng hợp

| Bộ test | Ngày chạy | Seed | Số lần chạy | PASS | Phép kiểm | Lỗi | Thời gian mô phỏng |
|---|---|---|---:|---:|---:|---:|---:|
| Bộ `public` (20 test P của giảng viên) | 16/12/2026 | 1, 7, 2026 | 60 | 60 | 1.697.109 | 0 | 985 s |
| Bộ `all`: 20 test P và 108 test H mã hoá (bước 8) | 17/12/2026 | 1, 7 | 256 | 256 | 26.335.688 | 0 | 8094 s |
| Bộ `all` với seed 2026 | 17/12/2026 | 2026 | 128 | 128 | 13.204.207 | 0 | 1325 s |
| Bộ `doi` (39 test D), gắn `doi_checker` | 17/12/2026 | 1, 7, 2026 | 117 | 117 | 5.716.677 | 0 | 4520 s |
| Bộ `plan` (21 test mang mã mục kiểm), gắn `doi_checker` | 17/12/2026 | 1, 7, 2026 | 63 | 63 | 27.145.758 | 0 | 2826 s |
| Bộ `plan_p3` (2 test ngoài yêu cầu), gắn `doi_checker` | 17/12/2026 | 1 | 2 | 2 | 201.426 | 0 | 121 s |
| Bộ `spi` (25 test cho cầu SPI → APB và wrapper) | 17/12/2026 | 1, 7, 2026 | 75 | 75 | 9.864 | 0 | 1032 s |
| Bộ `public` trên testbench của đội (bước 3) | 17/12/2026 | 1 | 20 | 20 | 565.703 | 0 | 405 s |
| **Tổng** | | | **721** | **721** | **74.876.432** | **0** | 19.308 s |

Không lần chạy nào FAIL. Ngoài các bộ trên, phần tự kiểm gói H trên module rỗng `tb/stub/apb_uart.v` đã chạy đủ 108 test; cả 108 đều FAIL như mong đợi ([results/hidden_stub_s1.csv](results/hidden_stub_s1.csv)).

## Bộ `public` (20 test P của giảng viên)

- Ngày chạy: 16/12/2026. Seed: 1, 7, 2026. Kết quả: **PASS 60/60**, 1.697.109 phép kiểm, 0 lỗi, tổng 985 s.
- Lệnh (trong `apb-uart-sinh-vien/public-tests` hoặc bản sao của nó): `make regress SUITE=public SEEDS="1 7 2026"`
- Dữ liệu gốc: [results/public_s1-7-2026.csv](results/public_s1-7-2026.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_<test>_<seed>/sim.log`.
- Ghi chú: thư mục `run_P*_1` và `run_P*_7` sau đó bị lần chạy bộ `all` ngày 17/12 ghi đè (cùng RTL, cũng PASS); `run_P*_2026` vẫn là log của lần này.

| Test | seed 1 | seed 7 | seed 2026 | checks (tổng các seed) | sim.log (seed 2026) |
|---|---|---|---|---:|---|
| P1.1 | PASS | PASS | PASS | 147 | `run_P1.1_2026/sim.log` |
| P1.2 | PASS | PASS | PASS | 84 | `run_P1.2_2026/sim.log` |
| P1.3 | PASS | PASS | PASS | 492 | `run_P1.3_2026/sim.log` |
| P2.1 | PASS | PASS | PASS | 198 | `run_P2.1_2026/sim.log` |
| P2.2 | PASS | PASS | PASS | 471.735 | `run_P2.2_2026/sim.log` |
| P2.3 | PASS | PASS | PASS | 168 | `run_P2.3_2026/sim.log` |
| P3.1 | PASS | PASS | PASS | 61.983 | `run_P3.1_2026/sim.log` |
| P3.2 | PASS | PASS | PASS | 20.688 | `run_P3.2_2026/sim.log` |
| P3.3 | PASS | PASS | PASS | 16.239 | `run_P3.3_2026/sim.log` |
| P3.4 | PASS | PASS | PASS | 9.921 | `run_P3.4_2026/sim.log` |
| P4.1 | PASS | PASS | PASS | 480 | `run_P4.1_2026/sim.log` |
| P4.2 | PASS | PASS | PASS | 108 | `run_P4.2_2026/sim.log` |
| P4.3 | PASS | PASS | PASS | 216 | `run_P4.3_2026/sim.log` |
| P4.4 | PASS | PASS | PASS | 312 | `run_P4.4_2026/sim.log` |
| P4.5 | PASS | PASS | PASS | 138 | `run_P4.5_2026/sim.log` |
| P5.1 | PASS | PASS | PASS | 102 | `run_P5.1_2026/sim.log` |
| P5.2 | PASS | PASS | PASS | 45 | `run_P5.2_2026/sim.log` |
| P6.1 | PASS | PASS | PASS | 117.921 | `run_P6.1_2026/sim.log` |
| P6.2 | PASS | PASS | PASS | 9.972 | `run_P6.2_2026/sim.log` |
| P7.1 | PASS | PASS | PASS | 986.160 | `run_P7.1_2026/sim.log` |

## Bộ `all`: 20 test P và 108 test H mã hoá (bước 8)

- Ngày chạy: 17/12/2026. Seed: 1, 7. Kết quả: **PASS 256/256**, 26.335.688 phép kiểm, 0 lỗi, tổng 8094 s.
- Lệnh (trong `apb-uart-sinh-vien/public-tests` hoặc bản sao của nó): `make regress SUITE=all FILES_F=files_hidden.f SEEDS="1 7"`
- Dữ liệu gốc: [results/hidden_all_PH_s1-7.csv](results/hidden_all_PH_s1-7.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_<test>_<seed>/sim.log`.

| Test | seed 1 | seed 7 | checks (tổng các seed) | sim.log (seed 1) |
|---|---|---|---:|---|
| P1.1 | PASS | PASS | 98 | `run_P1.1_1/sim.log` |
| P1.2 | PASS | PASS | 56 | `run_P1.2_1/sim.log` |
| P1.3 | PASS | PASS | 328 | `run_P1.3_1/sim.log` |
| P2.1 | PASS | PASS | 132 | `run_P2.1_1/sim.log` |
| P2.2 | PASS | PASS | 314.490 | `run_P2.2_1/sim.log` |
| P2.3 | PASS | PASS | 112 | `run_P2.3_1/sim.log` |
| P3.1 | PASS | PASS | 41.322 | `run_P3.1_1/sim.log` |
| P3.2 | PASS | PASS | 13.792 | `run_P3.2_1/sim.log` |
| P3.3 | PASS | PASS | 10.826 | `run_P3.3_1/sim.log` |
| P3.4 | PASS | PASS | 6.614 | `run_P3.4_1/sim.log` |
| P4.1 | PASS | PASS | 320 | `run_P4.1_1/sim.log` |
| P4.2 | PASS | PASS | 72 | `run_P4.2_1/sim.log` |
| P4.3 | PASS | PASS | 144 | `run_P4.3_1/sim.log` |
| P4.4 | PASS | PASS | 208 | `run_P4.4_1/sim.log` |
| P4.5 | PASS | PASS | 92 | `run_P4.5_1/sim.log` |
| P5.1 | PASS | PASS | 68 | `run_P5.1_1/sim.log` |
| P5.2 | PASS | PASS | 30 | `run_P5.2_1/sim.log` |
| P6.1 | PASS | PASS | 78.614 | `run_P6.1_1/sim.log` |
| P6.2 | PASS | PASS | 6.648 | `run_P6.2_1/sim.log` |
| P7.1 | PASS | PASS | 657.440 | `run_P7.1_1/sim.log` |
| H1.01 | PASS | PASS | 6.684 | `run_H1.01_1/sim.log` |
| H1.02 | PASS | PASS | 288 | `run_H1.02_1/sim.log` |
| H1.03 | PASS | PASS | 1.536 | `run_H1.03_1/sim.log` |
| H1.04 | PASS | PASS | 2.400 | `run_H1.04_1/sim.log` |
| H1.05 | PASS | PASS | 252 | `run_H1.05_1/sim.log` |
| H1.06 | PASS | PASS | 6.584 | `run_H1.06_1/sim.log` |
| H1.07 | PASS | PASS | 604 | `run_H1.07_1/sim.log` |
| H1.08 | PASS | PASS | 1.200 | `run_H1.08_1/sim.log` |
| H1.09 | PASS | PASS | 722 | `run_H1.09_1/sim.log` |
| H1.10 | PASS | PASS | 242 | `run_H1.10_1/sim.log` |
| H1.11 | PASS | PASS | 150 | `run_H1.11_1/sim.log` |
| H1.12 | PASS | PASS | 320 | `run_H1.12_1/sim.log` |
| H2.01 | PASS | PASS | 696 | `run_H2.01_1/sim.log` |
| H2.02 | PASS | PASS | 120 | `run_H2.02_1/sim.log` |
| H2.03 | PASS | PASS | 78.640 | `run_H2.03_1/sim.log` |
| H2.04 | PASS | PASS | 157.228 | `run_H2.04_1/sim.log` |
| H2.05 | PASS | PASS | 78.634 | `run_H2.05_1/sim.log` |
| H2.06 | PASS | PASS | 68 | `run_H2.06_1/sim.log` |
| H2.07 | PASS | PASS | 78.666 | `run_H2.07_1/sim.log` |
| H2.08 | PASS | PASS | 64 | `run_H2.08_1/sim.log` |
| H2.09 | PASS | PASS | 78.670 | `run_H2.09_1/sim.log` |
| H2.10 | PASS | PASS | 112 | `run_H2.10_1/sim.log` |
| H3.01 | PASS | PASS | 35.828 | `run_H3.01_1/sim.log` |
| H3.02 | PASS | PASS | 35.648 | `run_H3.02_1/sim.log` |
| H3.03 | PASS | PASS | 35.480 | `run_H3.03_1/sim.log` |
| H3.04 | PASS | PASS | 35.450 | `run_H3.04_1/sim.log` |
| H3.05 | PASS | PASS | 34.736 | `run_H3.05_1/sim.log` |
| H3.06 | PASS | PASS | 34.202 | `run_H3.06_1/sim.log` |
| H3.07 | PASS | PASS | 32.600 | `run_H3.07_1/sim.log` |
| H3.08 | PASS | PASS | 100.524 | `run_H3.08_1/sim.log` |
| H3.09 | PASS | PASS | 149.656 | `run_H3.09_1/sim.log` |
| H3.10 | PASS | PASS | 38.078 | `run_H3.10_1/sim.log` |
| H3.11 | PASS | PASS | 41.990 | `run_H3.11_1/sim.log` |
| H3.12 | PASS | PASS | 19.708 | `run_H3.12_1/sim.log` |
| H3.13 | PASS | PASS | 6.676 | `run_H3.13_1/sim.log` |
| H3.14 | PASS | PASS | 11.474 | `run_H3.14_1/sim.log` |
| H3.15 | PASS | PASS | 6.638 | `run_H3.15_1/sim.log` |
| H3.16 | PASS | PASS | 121.614 | `run_H3.16_1/sim.log` |
| H3.17 | PASS | PASS | 131.222 | `run_H3.17_1/sim.log` |
| H3.18 | PASS | PASS | 3.972 | `run_H3.18_1/sim.log` |
| H3.19 | PASS | PASS | 39.638 | `run_H3.19_1/sim.log` |
| H3.20 | PASS | PASS | 30.746 | `run_H3.20_1/sim.log` |
| H3.21 | PASS | PASS | 27.266 | `run_H3.21_1/sim.log` |
| H3.22 | PASS | PASS | 21.110 | `run_H3.22_1/sim.log` |
| H3.23 | PASS | PASS | 6.401.660 | `run_H3.23_1/sim.log` |
| H3.24 | PASS | PASS | 6.392.414 | `run_H3.24_1/sim.log` |
| H3.25 | PASS | PASS | 6.389.612 | `run_H3.25_1/sim.log` |
| H3.26 | PASS | PASS | 6.572 | `run_H3.26_1/sim.log` |
| H3.27 | PASS | PASS | 66 | `run_H3.27_1/sim.log` |
| H3.28 | PASS | PASS | 6.604 | `run_H3.28_1/sim.log` |
| H3.29 | PASS | PASS | 65.596 | `run_H3.29_1/sim.log` |
| H3.30 | PASS | PASS | 13.124 | `run_H3.30_1/sim.log` |
| H4.01 | PASS | PASS | 44.138 | `run_H4.01_1/sim.log` |
| H4.02 | PASS | PASS | 44.522 | `run_H4.02_1/sim.log` |
| H4.03 | PASS | PASS | 44.960 | `run_H4.03_1/sim.log` |
| H4.04 | PASS | PASS | 43.934 | `run_H4.04_1/sim.log` |
| H4.05 | PASS | PASS | 44.480 | `run_H4.05_1/sim.log` |
| H4.06 | PASS | PASS | 44.750 | `run_H4.06_1/sim.log` |
| H4.07 | PASS | PASS | 43.556 | `run_H4.07_1/sim.log` |
| H4.08 | PASS | PASS | 44.222 | `run_H4.08_1/sim.log` |
| H4.09 | PASS | PASS | 44.510 | `run_H4.09_1/sim.log` |
| H4.10 | PASS | PASS | 42.794 | `run_H4.10_1/sim.log` |
| H4.11 | PASS | PASS | 43.490 | `run_H4.11_1/sim.log` |
| H4.12 | PASS | PASS | 43.970 | `run_H4.12_1/sim.log` |
| H4.13 | PASS | PASS | 41.924 | `run_H4.13_1/sim.log` |
| H4.14 | PASS | PASS | 42.464 | `run_H4.14_1/sim.log` |
| H4.15 | PASS | PASS | 42.980 | `run_H4.15_1/sim.log` |
| H4.16 | PASS | PASS | 40.976 | `run_H4.16_1/sim.log` |
| H4.17 | PASS | PASS | 40.592 | `run_H4.17_1/sim.log` |
| H4.18 | PASS | PASS | 41.486 | `run_H4.18_1/sim.log` |
| H4.19 | PASS | PASS | 38.480 | `run_H4.19_1/sim.log` |
| H4.20 | PASS | PASS | 38.144 | `run_H4.20_1/sim.log` |
| H4.21 | PASS | PASS | 37.742 | `run_H4.21_1/sim.log` |
| H4.22 | PASS | PASS | 504 | `run_H4.22_1/sim.log` |
| H4.23 | PASS | PASS | 360 | `run_H4.23_1/sim.log` |
| H4.24 | PASS | PASS | 720 | `run_H4.24_1/sim.log` |
| H4.25 | PASS | PASS | 432 | `run_H4.25_1/sim.log` |
| H4.26 | PASS | PASS | 544 | `run_H4.26_1/sim.log` |
| H4.27 | PASS | PASS | 216 | `run_H4.27_1/sim.log` |
| H4.28 | PASS | PASS | 100.726 | `run_H4.28_1/sim.log` |
| H4.29 | PASS | PASS | 360.258 | `run_H4.29_1/sim.log` |
| H4.30 | PASS | PASS | 174 | `run_H4.30_1/sim.log` |
| H4.31 | PASS | PASS | 268 | `run_H4.31_1/sim.log` |
| H4.32 | PASS | PASS | 114 | `run_H4.32_1/sim.log` |
| H4.33 | PASS | PASS | 624 | `run_H4.33_1/sim.log` |
| H4.34 | PASS | PASS | 136 | `run_H4.34_1/sim.log` |
| H4.35 | PASS | PASS | 78.542 | `run_H4.35_1/sim.log` |
| H4.36 | PASS | PASS | 7.153 | `run_H4.36_1/sim.log` |
| H5.01 | PASS | PASS | 198 | `run_H5.01_1/sim.log` |
| H5.02 | PASS | PASS | 88 | `run_H5.02_1/sim.log` |
| H5.03 | PASS | PASS | 170 | `run_H5.03_1/sim.log` |
| H5.04 | PASS | PASS | 210 | `run_H5.04_1/sim.log` |
| H5.05 | PASS | PASS | 52 | `run_H5.05_1/sim.log` |
| H5.06 | PASS | PASS | 60 | `run_H5.06_1/sim.log` |
| H5.07 | PASS | PASS | 1.241.624 | `run_H5.07_1/sim.log` |
| H5.08 | PASS | PASS | 92 | `run_H5.08_1/sim.log` |
| H6.01 | PASS | PASS | 85.670 | `run_H6.01_1/sim.log` |
| H6.02 | PASS | PASS | 68 | `run_H6.02_1/sim.log` |
| H6.03 | PASS | PASS | 84 | `run_H6.03_1/sim.log` |
| H6.04 | PASS | PASS | 84 | `run_H6.04_1/sim.log` |
| H6.05 | PASS | PASS | 84 | `run_H6.05_1/sim.log` |
| H6.06 | PASS | PASS | 84 | `run_H6.06_1/sim.log` |
| H6.07 | PASS | PASS | 6.684 | `run_H6.07_1/sim.log` |
| H6.08 | PASS | PASS | 6.640 | `run_H6.08_1/sim.log` |
| H7.01 | PASS | PASS | 395.746 | `run_H7.01_1/sim.log` |
| H7.02 | PASS | PASS | 440.878 | `run_H7.02_1/sim.log` |
| H7.03 | PASS | PASS | 434.878 | `run_H7.03_1/sim.log` |
| H7.04 | PASS | PASS | 382.219 | `run_H7.04_1/sim.log` |

## Bộ `all` với seed 2026

- Ngày chạy: 17/12/2026. Seed: 2026. Kết quả: **PASS 128/128**, 13.204.207 phép kiểm, 0 lỗi, tổng 1325 s.
- Lệnh (trong `apb-uart-sinh-vien/public-tests`): `make regress SUITE=all FILES_F=files_hidden.f SEEDS=2026`
- Dữ liệu gốc: [results/hidden_all_PH_s2026.csv](results/hidden_all_PH_s2026.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_<test>_2026/sim.log`.

| Test | seed 2026 | checks | sim.log |
|---|---|---:|---|
| P1.1 | PASS | 49 | `run_P1.1_2026/sim.log` |
| P1.2 | PASS | 28 | `run_P1.2_2026/sim.log` |
| P1.3 | PASS | 164 | `run_P1.3_2026/sim.log` |
| P2.1 | PASS | 66 | `run_P2.1_2026/sim.log` |
| P2.2 | PASS | 157.245 | `run_P2.2_2026/sim.log` |
| P2.3 | PASS | 56 | `run_P2.3_2026/sim.log` |
| P3.1 | PASS | 20.661 | `run_P3.1_2026/sim.log` |
| P3.2 | PASS | 6.896 | `run_P3.2_2026/sim.log` |
| P3.3 | PASS | 5.413 | `run_P3.3_2026/sim.log` |
| P3.4 | PASS | 3.307 | `run_P3.4_2026/sim.log` |
| P4.1 | PASS | 160 | `run_P4.1_2026/sim.log` |
| P4.2 | PASS | 36 | `run_P4.2_2026/sim.log` |
| P4.3 | PASS | 72 | `run_P4.3_2026/sim.log` |
| P4.4 | PASS | 104 | `run_P4.4_2026/sim.log` |
| P4.5 | PASS | 46 | `run_P4.5_2026/sim.log` |
| P5.1 | PASS | 34 | `run_P5.1_2026/sim.log` |
| P5.2 | PASS | 15 | `run_P5.2_2026/sim.log` |
| P6.1 | PASS | 39.307 | `run_P6.1_2026/sim.log` |
| P6.2 | PASS | 3.324 | `run_P6.2_2026/sim.log` |
| P7.1 | PASS | 328.720 | `run_P7.1_2026/sim.log` |
| H1.01 | PASS | 3.342 | `run_H1.01_2026/sim.log` |
| H1.02 | PASS | 144 | `run_H1.02_2026/sim.log` |
| H1.03 | PASS | 768 | `run_H1.03_2026/sim.log` |
| H1.04 | PASS | 1.200 | `run_H1.04_2026/sim.log` |
| H1.05 | PASS | 126 | `run_H1.05_2026/sim.log` |
| H1.06 | PASS | 3.292 | `run_H1.06_2026/sim.log` |
| H1.07 | PASS | 302 | `run_H1.07_2026/sim.log` |
| H1.08 | PASS | 600 | `run_H1.08_2026/sim.log` |
| H1.09 | PASS | 361 | `run_H1.09_2026/sim.log` |
| H1.10 | PASS | 121 | `run_H1.10_2026/sim.log` |
| H1.11 | PASS | 75 | `run_H1.11_2026/sim.log` |
| H1.12 | PASS | 160 | `run_H1.12_2026/sim.log` |
| H2.01 | PASS | 348 | `run_H2.01_2026/sim.log` |
| H2.02 | PASS | 60 | `run_H2.02_2026/sim.log` |
| H2.03 | PASS | 39.320 | `run_H2.03_2026/sim.log` |
| H2.04 | PASS | 78.614 | `run_H2.04_2026/sim.log` |
| H2.05 | PASS | 39.317 | `run_H2.05_2026/sim.log` |
| H2.06 | PASS | 34 | `run_H2.06_2026/sim.log` |
| H2.07 | PASS | 39.333 | `run_H2.07_2026/sim.log` |
| H2.08 | PASS | 32 | `run_H2.08_2026/sim.log` |
| H2.09 | PASS | 39.335 | `run_H2.09_2026/sim.log` |
| H2.10 | PASS | 56 | `run_H2.10_2026/sim.log` |
| H3.01 | PASS | 17.914 | `run_H3.01_2026/sim.log` |
| H3.02 | PASS | 17.824 | `run_H3.02_2026/sim.log` |
| H3.03 | PASS | 17.740 | `run_H3.03_2026/sim.log` |
| H3.04 | PASS | 17.725 | `run_H3.04_2026/sim.log` |
| H3.05 | PASS | 17.368 | `run_H3.05_2026/sim.log` |
| H3.06 | PASS | 17.101 | `run_H3.06_2026/sim.log` |
| H3.07 | PASS | 16.300 | `run_H3.07_2026/sim.log` |
| H3.08 | PASS | 50.262 | `run_H3.08_2026/sim.log` |
| H3.09 | PASS | 74.828 | `run_H3.09_2026/sim.log` |
| H3.10 | PASS | 19.039 | `run_H3.10_2026/sim.log` |
| H3.11 | PASS | 20.995 | `run_H3.11_2026/sim.log` |
| H3.12 | PASS | 9.854 | `run_H3.12_2026/sim.log` |
| H3.13 | PASS | 3.338 | `run_H3.13_2026/sim.log` |
| H3.14 | PASS | 5.737 | `run_H3.14_2026/sim.log` |
| H3.15 | PASS | 3.319 | `run_H3.15_2026/sim.log` |
| H3.16 | PASS | 60.807 | `run_H3.16_2026/sim.log` |
| H3.17 | PASS | 65.611 | `run_H3.17_2026/sim.log` |
| H3.18 | PASS | 1.986 | `run_H3.18_2026/sim.log` |
| H3.19 | PASS | 19.819 | `run_H3.19_2026/sim.log` |
| H3.20 | PASS | 15.373 | `run_H3.20_2026/sim.log` |
| H3.21 | PASS | 13.633 | `run_H3.21_2026/sim.log` |
| H3.22 | PASS | 10.555 | `run_H3.22_2026/sim.log` |
| H3.23 | PASS | 3.244.012 | `run_H3.23_2026/sim.log` |
| H3.24 | PASS | 3.241.579 | `run_H3.24_2026/sim.log` |
| H3.25 | PASS | 3.147.250 | `run_H3.25_2026/sim.log` |
| H3.26 | PASS | 3.286 | `run_H3.26_2026/sim.log` |
| H3.27 | PASS | 33 | `run_H3.27_2026/sim.log` |
| H3.28 | PASS | 3.302 | `run_H3.28_2026/sim.log` |
| H3.29 | PASS | 32.798 | `run_H3.29_2026/sim.log` |
| H3.30 | PASS | 6.562 | `run_H3.30_2026/sim.log` |
| H4.01 | PASS | 22.069 | `run_H4.01_2026/sim.log` |
| H4.02 | PASS | 22.261 | `run_H4.02_2026/sim.log` |
| H4.03 | PASS | 22.480 | `run_H4.03_2026/sim.log` |
| H4.04 | PASS | 21.967 | `run_H4.04_2026/sim.log` |
| H4.05 | PASS | 22.240 | `run_H4.05_2026/sim.log` |
| H4.06 | PASS | 22.375 | `run_H4.06_2026/sim.log` |
| H4.07 | PASS | 21.778 | `run_H4.07_2026/sim.log` |
| H4.08 | PASS | 22.111 | `run_H4.08_2026/sim.log` |
| H4.09 | PASS | 22.255 | `run_H4.09_2026/sim.log` |
| H4.10 | PASS | 21.397 | `run_H4.10_2026/sim.log` |
| H4.11 | PASS | 21.745 | `run_H4.11_2026/sim.log` |
| H4.12 | PASS | 21.985 | `run_H4.12_2026/sim.log` |
| H4.13 | PASS | 20.962 | `run_H4.13_2026/sim.log` |
| H4.14 | PASS | 21.232 | `run_H4.14_2026/sim.log` |
| H4.15 | PASS | 21.490 | `run_H4.15_2026/sim.log` |
| H4.16 | PASS | 20.488 | `run_H4.16_2026/sim.log` |
| H4.17 | PASS | 20.296 | `run_H4.17_2026/sim.log` |
| H4.18 | PASS | 20.743 | `run_H4.18_2026/sim.log` |
| H4.19 | PASS | 19.240 | `run_H4.19_2026/sim.log` |
| H4.20 | PASS | 19.072 | `run_H4.20_2026/sim.log` |
| H4.21 | PASS | 18.871 | `run_H4.21_2026/sim.log` |
| H4.22 | PASS | 252 | `run_H4.22_2026/sim.log` |
| H4.23 | PASS | 180 | `run_H4.23_2026/sim.log` |
| H4.24 | PASS | 360 | `run_H4.24_2026/sim.log` |
| H4.25 | PASS | 216 | `run_H4.25_2026/sim.log` |
| H4.26 | PASS | 272 | `run_H4.26_2026/sim.log` |
| H4.27 | PASS | 108 | `run_H4.27_2026/sim.log` |
| H4.28 | PASS | 50.363 | `run_H4.28_2026/sim.log` |
| H4.29 | PASS | 180.129 | `run_H4.29_2026/sim.log` |
| H4.30 | PASS | 87 | `run_H4.30_2026/sim.log` |
| H4.31 | PASS | 134 | `run_H4.31_2026/sim.log` |
| H4.32 | PASS | 57 | `run_H4.32_2026/sim.log` |
| H4.33 | PASS | 312 | `run_H4.33_2026/sim.log` |
| H4.34 | PASS | 68 | `run_H4.34_2026/sim.log` |
| H4.35 | PASS | 39.271 | `run_H4.35_2026/sim.log` |
| H4.36 | PASS | 3.569 | `run_H4.36_2026/sim.log` |
| H5.01 | PASS | 99 | `run_H5.01_2026/sim.log` |
| H5.02 | PASS | 44 | `run_H5.02_2026/sim.log` |
| H5.03 | PASS | 85 | `run_H5.03_2026/sim.log` |
| H5.04 | PASS | 105 | `run_H5.04_2026/sim.log` |
| H5.05 | PASS | 26 | `run_H5.05_2026/sim.log` |
| H5.06 | PASS | 30 | `run_H5.06_2026/sim.log` |
| H5.07 | PASS | 620.812 | `run_H5.07_2026/sim.log` |
| H5.08 | PASS | 46 | `run_H5.08_2026/sim.log` |
| H6.01 | PASS | 42.835 | `run_H6.01_2026/sim.log` |
| H6.02 | PASS | 34 | `run_H6.02_2026/sim.log` |
| H6.03 | PASS | 42 | `run_H6.03_2026/sim.log` |
| H6.04 | PASS | 42 | `run_H6.04_2026/sim.log` |
| H6.05 | PASS | 42 | `run_H6.05_2026/sim.log` |
| H6.06 | PASS | 42 | `run_H6.06_2026/sim.log` |
| H6.07 | PASS | 3.342 | `run_H6.07_2026/sim.log` |
| H6.08 | PASS | 3.320 | `run_H6.08_2026/sim.log` |
| H7.01 | PASS | 194.813 | `run_H7.01_2026/sim.log` |
| H7.02 | PASS | 221.522 | `run_H7.02_2026/sim.log` |
| H7.03 | PASS | 215.810 | `run_H7.03_2026/sim.log` |
| H7.04 | PASS | 190.088 | `run_H7.04_2026/sim.log` |

## Bộ `doi` (39 test D), gắn `doi_checker`

- Ngày chạy: 17/12/2026. Seed: 1, 7, 2026. Kết quả: **PASS 117/117**, 5.716.677 phép kiểm, 0 lỗi, tổng 4520 s.
- Lệnh (trong `apb-uart-sinh-vien/public-tests/run_team_suites/logs` hoặc bản sao của nó): `make regress SUITE=doi FILES_F=files_doi.f SEEDS="1 7 2026" TOP="tb_top doi_top" RUNTAG=_sva`
- Dữ liệu gốc: [results/doi_sva_s1-7-2026.csv](results/doi_sva_s1-7-2026.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_team_suites/logs/run_<test>_<seed>_sva/sim.log`.

| Test | seed 1 | seed 7 | seed 2026 | checks (tổng các seed) | sim.log (seed 1) |
|---|---|---|---|---:|---|
| D1.01 | PASS | PASS | PASS | 4.431 | `run_D1.01_1_sva/sim.log` |
| D1.02 | PASS | PASS | PASS | 1.314 | `run_D1.02_1_sva/sim.log` |
| D1.03 | PASS | PASS | PASS | 10.005 | `run_D1.03_1_sva/sim.log` |
| D1.04 | PASS | PASS | PASS | 9.981 | `run_D1.04_1_sva/sim.log` |
| D2.01 | PASS | PASS | PASS | 576 | `run_D2.01_1_sva/sim.log` |
| D2.02 | PASS | PASS | PASS | 471.603 | `run_D2.02_1_sva/sim.log` |
| D2.03 | PASS | PASS | PASS | 23.604 | `run_D2.03_1_sva/sim.log` |
| D2.04 | PASS | PASS | PASS | 1.914 | `run_D2.04_1_sva/sim.log` |
| D3.01 | PASS | PASS | PASS | 18.147 | `run_D3.01_1_sva/sim.log` |
| D3.02 | PASS | PASS | PASS | 18.147 | `run_D3.02_1_sva/sim.log` |
| D3.03 | PASS | PASS | PASS | 17.940 | `run_D3.03_1_sva/sim.log` |
| D3.04 | PASS | PASS | PASS | 53.175 | `run_D3.04_1_sva/sim.log` |
| D3.05 | PASS | PASS | PASS | 52.104 | `run_D3.05_1_sva/sim.log` |
| D3.06 | PASS | PASS | PASS | 51.303 | `run_D3.06_1_sva/sim.log` |
| D3.07 | PASS | PASS | PASS | 48.900 | `run_D3.07_1_sva/sim.log` |
| D3.08 | PASS | PASS | PASS | 452.886 | `run_D3.08_1_sva/sim.log` |
| D3.09 | PASS | PASS | PASS | 43.137 | `run_D3.09_1_sva/sim.log` |
| D3.10 | PASS | PASS | PASS | 79.434 | `run_D3.10_1_sva/sim.log` |
| D4.01 | PASS | PASS | PASS | 200.424 | `run_D4.01_1_sva/sim.log` |
| D4.02 | PASS | PASS | PASS | 199.740 | `run_D4.02_1_sva/sim.log` |
| D4.03 | PASS | PASS | PASS | 198.426 | `run_D4.03_1_sva/sim.log` |
| D4.04 | PASS | PASS | PASS | 295.077 | `run_D4.04_1_sva/sim.log` |
| D4.05 | PASS | PASS | PASS | 288.327 | `run_D4.05_1_sva/sim.log` |
| D4.06 | PASS | PASS | PASS | 278.877 | `run_D4.06_1_sva/sim.log` |
| D4.07 | PASS | PASS | PASS | 259.041 | `run_D4.07_1_sva/sim.log` |
| D4.08 | PASS | PASS | PASS | 825.309 | `run_D4.08_1_sva/sim.log` |
| D4.09 | PASS | PASS | PASS | 1.512 | `run_D4.09_1_sva/sim.log` |
| D4.10 | PASS | PASS | PASS | 4.704 | `run_D4.10_1_sva/sim.log` |
| D4.11 | PASS | PASS | PASS | 168 | `run_D4.11_1_sva/sim.log` |
| D4.12 | PASS | PASS | PASS | 108 | `run_D4.12_1_sva/sim.log` |
| D5.01 | PASS | PASS | PASS | 2.304 | `run_D5.01_1_sva/sim.log` |
| D5.02 | PASS | PASS | PASS | 492.123 | `run_D5.02_1_sva/sim.log` |
| D6.01 | PASS | PASS | PASS | 150 | `run_D6.01_1_sva/sim.log` |
| D6.02 | PASS | PASS | PASS | 183 | `run_D6.02_1_sva/sim.log` |
| D6.03 | PASS | PASS | PASS | 141.480 | `run_D6.03_1_sva/sim.log` |
| D6.04 | PASS | PASS | PASS | 126 | `run_D6.04_1_sva/sim.log` |
| D6.05 | PASS | PASS | PASS | 99 | `run_D6.05_1_sva/sim.log` |
| D7.01 | PASS | PASS | PASS | 598.029 | `run_D7.01_1_sva/sim.log` |
| D7.02 | PASS | PASS | PASS | 571.869 | `run_D7.02_1_sva/sim.log` |

## Bộ `plan` (21 test mang mã mục kiểm), gắn `doi_checker`

- Ngày chạy: 17/12/2026. Seed: 1, 7, 2026. Kết quả: **PASS 63/63**, 27.145.758 phép kiểm, 0 lỗi, tổng 2826 s.
- Lệnh (trong `apb-uart-sinh-vien/public-tests/run_team_suites/logs` hoặc bản sao của nó): `make regress SUITE=plan FILES_F=files_plan.f SEEDS="1 7 2026" TOP="tb_top doi_top" RUNTAG=_sva`
- Dữ liệu gốc: [results/plan_sva_s1-7-2026.csv](results/plan_sva_s1-7-2026.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_team_suites/logs/run_<test>_<seed>_sva/sim.log`.

| Test | seed 1 | seed 7 | seed 2026 | checks (tổng các seed) | sim.log (seed 1) |
|---|---|---|---|---:|---|
| REG-04 | PASS | PASS | PASS | 4.041 | `run_REG-04_1_sva/sim.log` |
| REG-06 | PASS | PASS | PASS | 309 | `run_REG-06_1_sva/sim.log` |
| REG-19 | PASS | PASS | PASS | 239.691 | `run_REG-19_1_sva/sim.log` |
| ERR-03 | PASS | PASS | PASS | 237 | `run_ERR-03_1_sva/sim.log` |
| ERR-07 | PASS | PASS | PASS | 432 | `run_ERR-07_1_sva/sim.log` |
| ERR-10 | PASS | PASS | PASS | 213 | `run_ERR-10_1_sva/sim.log` |
| ERR-12 | PASS | PASS | PASS | 542.130 | `run_ERR-12_1_sva/sim.log` |
| IRQ-05 | PASS | PASS | PASS | 252 | `run_IRQ-05_1_sva/sim.log` |
| IRQ-06 | PASS | PASS | PASS | 82.662 | `run_IRQ-06_1_sva/sim.log` |
| RST-05 | PASS | PASS | PASS | 177 | `run_RST-05_1_sva/sim.log` |
| RST-06 | PASS | PASS | PASS | 7.080 | `run_RST-06_1_sva/sim.log` |
| RST-07 | PASS | PASS | PASS | 4.902 | `run_RST-07_1_sva/sim.log` |
| TX-05 | PASS | PASS | PASS | 116.739 | `run_TX-05_1_sva/sim.log` |
| TX-06 | PASS | PASS | PASS | 1.893 | `run_TX-06_1_sva/sim.log` |
| TX-10 | PASS | PASS | PASS | 495.924 | `run_TX-10_1_sva/sim.log` |
| TX-12 | PASS | PASS | PASS | 9.981 | `run_TX-12_1_sva/sim.log` |
| RX-04 | PASS | PASS | PASS | 12.114 | `run_RX-04_1_sva/sim.log` |
| RX-09 | PASS | PASS | PASS | 2.034 | `run_RX-09_1_sva/sim.log` |
| SYS-03 | PASS | PASS | PASS | 3.422.574 | `run_SYS-03_1_sva/sim.log` |
| TX-20 | PASS | PASS | PASS | 147.207 | `run_TX-20_1_sva/sim.log` |
| RX-20 | PASS | PASS | PASS | 22.055.166 | `run_RX-20_1_sva/sim.log` |

## Bộ `plan_p3` (2 test ngoài yêu cầu), gắn `doi_checker`

- Ngày chạy: 17/12/2026. Seed: 1. Kết quả: **PASS 2/2**, 201.426 phép kiểm, 0 lỗi, tổng 121 s.
- Lệnh (trong `apb-uart-sinh-vien/public-tests/run_team_suites/logs` hoặc bản sao của nó): `make regress SUITE=plan_p3 FILES_F=files_plan.f TOP="tb_top doi_top" RUNTAG=_sva`
- Dữ liệu gốc: [results/plan_p3_sva_s1.csv](results/plan_p3_sva_s1.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_team_suites/logs/run_<test>_<seed>_sva/sim.log`.

| Test | seed 1 | checks (tổng các seed) | sim.log (seed 1) |
|---|---|---:|---|
| RX-02 | PASS | 82.155 | `run_RX-02_1_sva/sim.log` |
| RX-19 | PASS | 119.271 | `run_RX-19_1_sva/sim.log` |

## Bộ `spi` (25 test cho cầu SPI → APB và wrapper)

- Ngày chạy: 17/12/2026. Seed: 1, 7, 2026. Kết quả: **PASS 75/75**, 9.864 phép kiểm, 0 lỗi, tổng 1032 s.
- Lệnh (trong `apb-uart-sinh-vien/public-tests/run_team_suites/logs` hoặc bản sao của nó): `make regress SUITE=spi FILES_F=files_spi.f TOP=tb_tt_top RTL="<16 tệp rtl/*.v>" SEEDS="1 7 2026" COV=1 RUNTAG=_cov`
- Dữ liệu gốc: [results/spi_cov_s1-7-2026.csv](results/spi_cov_s1-7-2026.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_team_suites/logs/run_<test>_<seed>_cov/sim.log`.

| Test | seed 1 | seed 7 | seed 2026 | checks (tổng các seed) | sim.log (seed 1) |
|---|---|---|---|---:|---|
| SPI-01 | PASS | PASS | PASS | 924 | `run_SPI-01_1_cov/sim.log` |
| SPI-02 | PASS | PASS | PASS | 123 | `run_SPI-02_1_cov/sim.log` |
| SPI-03 | PASS | PASS | PASS | 30 | `run_SPI-03_1_cov/sim.log` |
| SPI-04 | PASS | PASS | PASS | 123 | `run_SPI-04_1_cov/sim.log` |
| SPI-05 | PASS | PASS | PASS | 195 | `run_SPI-05_1_cov/sim.log` |
| SPI-06 | PASS | PASS | PASS | 201 | `run_SPI-06_1_cov/sim.log` |
| SPI-07 | PASS | PASS | PASS | 24 | `run_SPI-07_1_cov/sim.log` |
| SPI-08 | PASS | PASS | PASS | 33 | `run_SPI-08_1_cov/sim.log` |
| SPI-09 | PASS | PASS | PASS | 288 | `run_SPI-09_1_cov/sim.log` |
| SPI-10 | PASS | PASS | PASS | 132 | `run_SPI-10_1_cov/sim.log` |
| SPI-11 | PASS | PASS | PASS | 108 | `run_SPI-11_1_cov/sim.log` |
| SPI-12 | PASS | PASS | PASS | 33 | `run_SPI-12_1_cov/sim.log` |
| SPI-13 | PASS | PASS | PASS | 690 | `run_SPI-13_1_cov/sim.log` |
| SPI-14 | PASS | PASS | PASS | 108 | `run_SPI-14_1_cov/sim.log` |
| SPI-15 | PASS | PASS | PASS | 99 | `run_SPI-15_1_cov/sim.log` |
| SPI-16 | PASS | PASS | PASS | 720 | `run_SPI-16_1_cov/sim.log` |
| SPI-17 | PASS | PASS | PASS | 390 | `run_SPI-17_1_cov/sim.log` |
| SPI-18 | PASS | PASS | PASS | 45 | `run_SPI-18_1_cov/sim.log` |
| SPI-19 | PASS | PASS | PASS | 930 | `run_SPI-19_1_cov/sim.log` |
| SPI-20 | PASS | PASS | PASS | 24 | `run_SPI-20_1_cov/sim.log` |
| SPI-21 | PASS | PASS | PASS | 51 | `run_SPI-21_1_cov/sim.log` |
| SPI-22 | PASS | PASS | PASS | 78 | `run_SPI-22_1_cov/sim.log` |
| SPI-23 | PASS | PASS | PASS | 252 | `run_SPI-23_1_cov/sim.log` |
| SPI-24 | PASS | PASS | PASS | 1.233 | `run_SPI-24_1_cov/sim.log` |
| SPI-25 | PASS | PASS | PASS | 3.030 | `run_SPI-25_1_cov/sim.log` |

## Bộ `public` chạy bằng testbench của đội (bước 3)

- Ngày chạy: 17/12/2026. Seed: 1. Kết quả: **PASS 20/20**, 565.703 phép kiểm, 0 lỗi, tổng 405 s.
- Lệnh: `make regress SUITE=public FILES_F=files_doi.f TOP="tb_top doi_top" RUNTAG=_doitb`. Lệnh này biên dịch `tests_pkg_doi.sv` của đội thay cho `tests_pkg.sv` và gắn thêm `doi_checker`.
- Dữ liệu gốc: [results/public_doitb_s1.csv](results/public_doitb_s1.csv). Log của một lần chạy: `apb-uart-sinh-vien/public-tests/run_team_suites/logs/run_<test>_<seed>_doitb/sim.log`.

| Test | seed 1 | checks (tổng các seed) | sim.log (seed 1) |
|---|---|---:|---|
| P1.1 | PASS | 49 | `run_P1.1_1_doitb/sim.log` |
| P1.2 | PASS | 28 | `run_P1.2_1_doitb/sim.log` |
| P1.3 | PASS | 164 | `run_P1.3_1_doitb/sim.log` |
| P2.1 | PASS | 66 | `run_P2.1_1_doitb/sim.log` |
| P2.2 | PASS | 157.245 | `run_P2.2_1_doitb/sim.log` |
| P2.3 | PASS | 56 | `run_P2.3_1_doitb/sim.log` |
| P3.1 | PASS | 20.661 | `run_P3.1_1_doitb/sim.log` |
| P3.2 | PASS | 6.896 | `run_P3.2_1_doitb/sim.log` |
| P3.3 | PASS | 5.413 | `run_P3.3_1_doitb/sim.log` |
| P3.4 | PASS | 3.307 | `run_P3.4_1_doitb/sim.log` |
| P4.1 | PASS | 160 | `run_P4.1_1_doitb/sim.log` |
| P4.2 | PASS | 36 | `run_P4.2_1_doitb/sim.log` |
| P4.3 | PASS | 72 | `run_P4.3_1_doitb/sim.log` |
| P4.4 | PASS | 104 | `run_P4.4_1_doitb/sim.log` |
| P4.5 | PASS | 46 | `run_P4.5_1_doitb/sim.log` |
| P5.1 | PASS | 34 | `run_P5.1_1_doitb/sim.log` |
| P5.2 | PASS | 15 | `run_P5.2_1_doitb/sim.log` |
| P6.1 | PASS | 39.307 | `run_P6.1_1_doitb/sim.log` |
| P6.2 | PASS | 3.324 | `run_P6.2_1_doitb/sim.log` |
| P7.1 | PASS | 328.720 | `run_P7.1_1_doitb/sim.log` |

