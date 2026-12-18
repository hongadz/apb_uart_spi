# Tiến độ 8 bước trong `HD-testplan-testbench.html`

File hướng dẫn `apb-uart-sinh-vien/HD-testplan-testbench.html` chia việc làm testbench thành 8 bước, mỗi bước có một "sản phẩm" cần nộp. File này ghi lại bước nào đã làm, sản phẩm nằm ở đâu và kết quả chạy ra sao.

- Công cụ: Questa Altera Starter FPGA Edition-64 2025.2 (vsim 2025.05) trên Windows 11.
- RTL: các tệp trong `rtl/`, lần sửa cuối ở commit `6e83172`.
- Ngày chạy: 16 và 17/12/2026.

## Tóm tắt

| Bước | Việc | Sản phẩm | Trạng thái |
|---|---|---|---|
| 1 | Tách yêu cầu kiểm được từ đặc tả | [docs/bang_yeu_cau.md](docs/bang_yeu_cau.md) | **Xong**: 81 dòng cho các mục 2, 4, 5, 6, 7 |
| 2 | Lập testplan | [docs/testplan.md](docs/testplan.md), cột Test của [docs/bang_yeu_cau.md](docs/bang_yeu_cau.md) | **Xong**: 81/81 yêu cầu trỏ tới test; cả 7 nhóm G1–G7 có test |
| 3 | Kiến trúc testbench | `dv/tb/` dùng khung `public-tests/tb/` của giảng viên | **Xong**: 20 test P chạy trên testbench của đội, PASS 20/20 |
| 4 | Viết test | `dv/tb/doi/`, `dv/tb/plan/`, `dv/tb/spi/`, `dv/suites/*.txt` | **Xong**: 87 test; `make regress SUITE=doi` PASS 117/117 |
| 5 | Assertion cấp cổng | [docs/assertions.md](docs/assertions.md), [dv/tb/doi/doi_checker.sv](dv/tb/doi/doi_checker.sv) | **Xong**: 9 assertion mới và 7 assertion SPI, mỗi cái ghi mục đặc tả |
| 6 | Chạy mô phỏng và gỡ lỗi | [docs/ket_qua_mo_phong.md](docs/ket_qua_mo_phong.md) | **Xong**: bảng E5, 721 lần chạy, không lần nào FAIL |
| 7 | Độ phủ mã và tự cài lỗi | [docs/do_phu_va_cai_loi.md](docs/do_phu_va_cai_loi.md) | **Xong**: độ phủ 100 %; 24 lỗi cài thử (m1–m12, M1–M12), bắt được cả 24 |
| 8 | Chạy bộ kiểm mã hoá 108 test H | [docs/results/hidden_all_PH_s1-7.csv](docs/results/hidden_all_PH_s1-7.csv), [docs/results/hidden_all_PH_s2026.csv](docs/results/hidden_all_PH_s2026.csv) | **Xong**: PASS 384/384 (seed 1, 7 và 2026). Tự kiểm trên module rỗng: 108/108 test H FAIL như mong đợi |

## Chi tiết từng bước

### Bước 1: bảng yêu cầu

**Sản phẩm yêu cầu:** bảng yêu cầu cho các mục 2, 4, 5, 6, 7 của đặc tả, khoảng 60–90 dòng. Mỗi dòng gồm mục đặc tả, điều kiện ban đầu, kích thích, tín hiệu quan sát, giá trị kỳ vọng và thời điểm kiểm.

**Đã làm:** [docs/bang_yeu_cau.md](docs/bang_yeu_cau.md) có 81 dòng:

| Nhóm | Thanh ghi và APB | Lỗi `pslverr` | Ngắt | Reset | Bộ phát | Bộ thu | Tích hợp |
|---|---|---|---|---|---|---|---|
| Số dòng | 16 | 13 | 6 | 7 | 16 | 20 | 3 |

Mọi cột quan sát chỉ dùng 16 cổng của DUT hoặc thanh ghi đọc qua APB, không dùng tên phân cấp bên trong DUT. File hướng dẫn nhắc rằng testbench dùng tên phân cấp sẽ không chạy được trên các bản lỗi của ban tổ chức. Ba câu hỏi về chỗ đặc tả chưa rõ nằm ở mục 8 của testplan.

### Bước 2: testplan

**Sản phẩm yêu cầu:** mỗi dòng của bảng yêu cầu trỏ tới ít nhất một mã test; nhóm G nào chưa có test thì bổ sung.

**Đã làm:**
- [docs/testplan.md](docs/testplan.md) có 106 mục kiểm, gồm cả 25 mục cho cầu SPI. Mỗi mục có ưu tiên, cấu hình, kích thích, điểm kiểm và tiêu chí đạt.
- Cột **Test** của bảng yêu cầu chính là bảng truy vết: cả 81/81 dòng đều có ít nhất một test hoặc assertion.
- Suite `doi` có test cho cả 7 nhóm: G1 4 test, G2 4, G3 10, G4 12, G5 2, G6 5, G7 2.

### Bước 3: kiến trúc testbench

**Sản phẩm yêu cầu:** thư mục `tb/` của đội biên dịch được với RTL của đội bằng `make sim TEST=P1.1`, và chạy được 20 test P.

**Đã làm:** đội dùng nguyên khung của giảng viên và chỉ thêm file trong `dv/`, không sửa file nào của khung. Có hai lần chạy làm bằng chứng:
- Khung gốc của giảng viên: `make regress SUITE=public SEEDS="1 7 2026"` cho PASS 60/60.
- Testbench của đội: `make regress SUITE=public FILES_F=files_doi.f TOP="tb_top doi_top"` biên dịch tệp của đội và gắn thêm `doi_checker`, cho PASS 20/20 (seed 1).

Trên bản Starter, Makefile và `coverage.sv` của khung phải sửa ba chỗ (covergroup, thư mục tạm của Windows, vị trí RTL). Chi tiết ở mục "Sửa để chạy được trên bản Starter" trong [README.md](README.md).

### Bước 4: viết test

**Sản phẩm yêu cầu:** mỗi dòng testplan có một task test; `make regress SUITE=doi` chạy hết bộ test của đội.

**Đã làm:**

| Suite | Số test | Tệp | Kết quả (3 seed) |
|---|---|---|---|
| `doi` | 39 | `dv/tb/doi/t_d1.sv` … `t_d7.sv` | PASS 117/117 |
| `plan` | 21 | `dv/tb/plan/t_plan.sv` | PASS 63/63 |
| `plan_p3` | 2 | `dv/tb/plan/t_plan.sv` | PASS 2/2 (seed 1) |
| `spi` | 25 | `dv/tb/spi/t_spi.sv` | PASS 75/75 |

- Mỗi mục kiểm trong testplan đều trỏ tới một test đã đăng ký trong `run_test()`.
- Mỗi task test đều có chú thích đầu ghi mục đặc tả, nội dung kiểm và tiêu chí đạt.
- Mọi so sánh đều đi qua `check()` hoặc `check_eq()`, nên mỗi test in đúng một dòng `PASS`/`FAIL` theo quy ước chấm.

Khác với file hướng dẫn: test của đội gom theo nhóm (`t_d3.sv` chứa mọi test G3), chứ không tách mỗi test một tệp `t_<mã>.sv`.

### Bước 5: assertion cấp cổng

**Sản phẩm yêu cầu:** danh sách assertion của đội, mỗi assertion ghi mục đặc tả trong chú thích.

**Đã làm:**
- [dv/tb/doi/doi_checker.sv](dv/tb/doi/doi_checker.sv) có 9 assertion mới ở chân APB/UART: chân ra khi reset, `tx` nghỉ trước start, bit rfu đọc bằng 0, E1, E2, E5, đọc hợp lệ không báo lỗi, soft reset không báo lỗi, và `irq` = 0 khi IER = 0. Module `doi_top` gắn checker vào `tb_top` bằng `bind`, nên không phải sửa `tb_top.sv` của khung.
- `dv/tb/spi/tt_checker.sv` có 7 assertion cho chân SPI và wrapper.
- [docs/assertions.md](docs/assertions.md) liệt kê cả hai bộ trên cùng 9 assertion của khung, mỗi cái kèm mục đặc tả.

Kiểm tra:
- Gắn `doi_checker`, các bộ `doi`, `plan`, `plan_p3` chạy PASS 182/182, không assertion nào báo sai trên RTL đúng.
- Trên ba bản RTL cài lỗi, assertion tương ứng đều bắt được: m4 bởi `ap_e2_write_ro`, m10 bởi `ap_irq_off`, m11 bởi `ap_rfu_read_zero`.

### Bước 6: chạy mô phỏng

**Sản phẩm yêu cầu:** bảng kết quả cho báo cáo mục E5, gồm mã test, seed, PASS/FAIL, đường dẫn `sim.log`, phiên bản Questa và ngày chạy.

**Đã làm:** [docs/ket_qua_mo_phong.md](docs/ket_qua_mo_phong.md) có bảng theo từng test cho 6 bộ: `public`, `all` (P và H), `doi`, `plan`, `plan_p3`, `spi`. Tổng cộng 721 lần chạy, PASS 721, gần 75 triệu phép kiểm, không lỗi nào. `summary.csv` của từng bộ được lưu trong [docs/results/](docs/results/).

Phần tự kiểm khung trên module rỗng (`make regress RTL=tb/stub/apb_uart.v`) đã chạy ngày 15/12. Mọi test đều FAIL, và assertion `ap_pready_const` báo lỗi như mong đợi.

### Bước 7: độ phủ và tự cài lỗi

**Sản phẩm yêu cầu:** bảng lỗi cài thử (mục đặc tả, mô tả lỗi, test phát hiện đầu tiên), và độ phủ ≥ 95 % hoặc giải thích từng dòng chưa phủ.

**Đã làm:** [docs/do_phu_va_cai_loi.md](docs/do_phu_va_cai_loi.md).
- **Độ phủ:** suite `doi` đạt 100 % statement, branch và FSM state ở mọi module của `apb_uart`. Suite `spi` đạt 100 % ở `spi2apb_ctrl`, `spi2apb_dp` và `tt_um_hust_apb_uart`. Không có dòng chưa phủ nào cần giải thích.
- **Cài lỗi:** 10 lỗi m1–m9 và m12 nằm ở đủ 8 mục mà file hướng dẫn khuyên kiểm (4.3, 4.5, 5.1, 5.2, 6.1, 6.2, 6.4, 7); riêng m1 nằm ở thanh ghi CFG (mục 4). Bộ `doi` bắt được 10/10, còn bộ `public` chỉ bắt 8/10. Thêm 2 lỗi m10, m11 để kiểm assertion. Ngoài ra còn 12 lỗi M1–M12 làm trước đó trên Questa 10.7c. Chúng đã được dựng lại và chạy lại trên bản Starter: 22/22 lần chạy test đích FAIL đúng chỗ.
- **Covergroup chức năng:** không đo được trên bản Starter, vì thiếu license `svverification`.

### Bước 8: bộ test mã hoá

**Sản phẩm yêu cầu:** `summary.csv` của bộ H trên RTL cuối cùng của đội, lưu cùng báo cáo.

**Đã làm:**
- `make regress SUITE=all FILES_F=files_hidden.f SEEDS="1 7"` cho PASS 256/256 (128 test × 2 seed), mất 2 giờ 15 phút. Mọi nhóm G1–G7 đều đủ, nên điểm phần A ước tính 40/40 ở cả hai seed.
- Chạy thêm seed 2026: PASS 128/128. Tính cả ba seed là PASS 384/384.
- `summary.csv` lưu ở [docs/results/hidden_all_PH_s1-7.csv](docs/results/hidden_all_PH_s1-7.csv) và [docs/results/hidden_all_PH_s2026.csv](docs/results/hidden_all_PH_s2026.csv).
- Gói mã hoá chạy được trên bản Starter 2025.2, dù file hướng dẫn mới thử nó trên Questa Sim-64 2025.1_2.

## Việc làm thêm ngoài 8 bước

Các việc này được làm ngày 17/12/2026, theo thứ tự từ nhanh đến chậm:

| Việc | Kết quả | Dữ liệu |
|---|---|---|
| Lockstep (`dv/lockstep/`): so RTL hiện tại với RTL ở `fb65615`, tức trước hai lần refactor giảm diện tích và lần sửa reset | 12/12 PASS (2 testbench × 6 seed × 2 triệu chu kỳ), 0 sai khác, 0 chu kỳ có X, mất 169 s | [docs/results/lockstep_fb65615.txt](docs/results/lockstep_fb65615.txt) |
| Dựng lại và chạy lại 12 lỗi M1–M12 trên bản Starter | 22/22 lần chạy test đích FAIL đúng chỗ như testplan ghi | [docs/results/mutants_M1-M12_starter.csv](docs/results/mutants_M1-M12_starter.csv) |
| `plan`, `plan_p3`, `spi` với `+BAUD_IDX` = 7, 8, 9 (230 400 / 460 800 / 921 600 baud), seed 1 | 3 × 48/48 PASS, 27 201 671 phép kiểm | [docs/results/baud_idx_7-8-9_s1.csv](docs/results/baud_idx_7-8-9_s1.csv) |
| Bộ `all` với seed 2026 | PASS 128/128 (20 P + 108 H), mọi nhóm G1–G7 đủ, 13 204 207 phép kiểm, 1 347 s | [docs/results/hidden_all_PH_s2026.csv](docs/results/hidden_all_PH_s2026.csv) |
| Tự kiểm gói H trên module rỗng: chạy nốt 62 test còn lại (H3.25–H7.04) | 62/62 FAIL như mong đợi; gộp với 46 test trước là 108/108 FAIL, tổng 19 670 s | [docs/results/hidden_stub_s1.csv](docs/results/hidden_stub_s1.csv) |

## Không làm được

| Việc | Lý do |
|---|---|
| Covergroup chức năng | Bản Starter không có license `svverification`. Cần Questa bản đầy đủ |

## Nơi lưu kết quả

- **Trong repo:** `docs/results/` chứa `summary.csv` của mọi bộ, bảng độ phủ, log lockstep (`lockstep_fb65615.txt`) và kết quả M1–M12 (`mutants_M1-M12_starter.csv`).
- **Chỉ trên máy đã chạy (`.gitignore`):**
  - `apb-uart-sinh-vien/public-tests/run_*`: log của `public`, `all` và lần chạy trên module rỗng.
  - `apb-uart-sinh-vien/public-tests/run_team_suites/logs/`: `sim.log` và `vlog.log` của các bộ test của đội.
  - `apb-uart-sinh-vien/public-tests/run_step7_doi/`: độ phủ và 12 bản RTL cài lỗi.

Lệnh chạy lại từng bước nằm ở mục "Hướng dẫn chạy" trong [README.md](README.md).
