# Bộ test của đội

Gồm ba suite: `doi` (39 test D), `plan` + `plan_p3` (test mang mã mục kiểm trong `docs/testplan.md`) và `spi` (25 test cho cầu SPI và wrapper Tiny Tapeout).

## Suite `doi`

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

Chép nội dung `dv/` vào `apb-uart-sinh-vien/public-tests/` của giảng viên (chỉ có file mới, không có file nào bị ghi đè), rồi chạy. Makefile tự lấy RTL từ `rtl/` ở gốc repo nhưng bỏ `spi2apb*` và `tt_um_*`, nên suite `spi` phải truyền đủ 16 file qua `RTL`:

```bash
cp -r dv/tb dv/suites dv/files_*.f apb-uart-sinh-vien/public-tests/
cd apb-uart-sinh-vien/public-tests
make regress SUITE=doi FILES_F=files_doi.f SEEDS="1 7 2026"
make sim TEST=D4.09 FILES_F=files_doi.f            # chạy một test
make regress SUITE=plan    FILES_F=files_plan.f SEEDS="1 7 2026"
make regress SUITE=plan_p3 FILES_F=files_plan.f
make regress SUITE=spi     FILES_F=files_spi.f TOP=tb_tt_top RTL="$(echo ../../rtl/*.v)" SEEDS="1 7 2026"
```

Muốn gắn thêm 9 assertion của đội (`tb/doi/doi_checker.sv`) vào `tb_top`, chạy suite `doi`, `plan`, `plan_p3` với `TOP="tb_top doi_top"`. Module `doi_top` chỉ chứa lệnh `bind`; bỏ nó đi thì test vẫn chạy như cũ, chỉ thiếu các assertion đó.

Với Questa 10.7c trên máy của đội, vopt bị lỗi back-end (vopt-1981/2064, cả với P1.1 của giảng viên). Khi đó thêm vào cuối lệnh `make`: `'VSIM_SUPP=-novopt -suppress 2685,2718,12110'`. Makefile không cần sửa.

Các test `plan` và `spi` chạy ở tốc độ "danh định" (mặc định 115 200 baud) đổi được tốc độ khi chạy bằng plusarg `+BAUD_IDX=<0..9>` (chỉ số vào `BAUD_RATE` của `tb_pkg`: 7 = 230 400, 8 = 460 800, 9 = 921 600), gắn vào `VSIM_SUPP`:

```bash
make regress SUITE=plan FILES_F=files_plan.f RUNTAG=_b9 'VSIM_SUPP=-novopt -suppress 2685,2718,12110 +BAUD_IDX=9'
```

Test cố ý dùng tốc độ riêng (ERR-07 9 600, ERR-12 2 400, SPI-06/22 2 400, TX-05 đủ 10 tốc độ, …) không đổi theo `+BAUD_IDX`.

| File | Vai trò |
|------|---------|
| `tb/tests_pkg_doi.sv` | bản sao `tb/tests_pkg.sv`, thêm các dòng include `doi/*.sv` và mã D* vào `run_test()`; giữ nguyên 20 test P |
| `tb/doi/t_d0_lib.sv` | tiện ích riêng: chờ chu kỳ, lái rx, khung có xung nhiễu giữa bit, đếm sườn xuống trên tx |
| `tb/doi/t_d1.sv` … `t_d7.sv` | thân test của từng nhóm |
| `tb/doi/doi_checker.sv` | 9 assertion của đội ở chân APB/UART (E1, E2, E5, bit rfu, irq khi IER = 0, chân khi reset, …), mỗi cái ghi mục đặc tả; module `doi_top` gắn nó vào `tb_top` bằng `bind`. Danh sách ở `docs/assertions.md` |
| `files_doi.f` | như `files.f` nhưng trỏ tới `tests_pkg_doi.sv` |
| `suites/doi.txt` | 39 mã test |
| `tb/tests_pkg_plan.sv`, `tb/plan/t_plan.sv` | suite `plan`: bản sao `tests_pkg_doi.sv` thêm 21 test mang mã mục kiểm (REG-04, ERR-03, …, SYS-03) |
| `files_plan.f`, `suites/plan.txt`, `suites/plan_p3.txt` | 21 test P1–P2 (gồm TX-20, RX-20) và 2 test P3 (RX-02 ±3 %, RX-19 tốc độ cộng điểm) |
| `tb/spi/tb_tt_top.sv` | top mới: nối `tt_um_hust_apb_uart` chỉ qua chân `ui_in`/`uo_out`/`uio_*` (hộp đen) |
| `tb/spi/spi_master.sv`, `tt_if.sv` | master SPI mode 0, khung 56 bit, ghi lại thời điểm từng sườn SCLK; có thể huỷ khung ở bit bất kỳ |
| `tb/spi/tt_checker.sv` | SVA: MISO = 0 khi cs_n = 1, MISO ổn định khi SCLK = 1, `uio_oe` = 0, `uo_out` không X, chân sau reset |
| `tb/spi/tests_pkg_spi.sv`, `t_spi.sv` | 25 test SPI-01…SPI-25; kỳ vọng thanh ghi lấy từ `RegModel` của giảng viên |
| `tb/spi/t_meas.sv` | test đo đạc, không thuộc suite `spi`: `MEAS-BAUD` (baud tối đa D = 1), `MEAS-PWR` / `MEAS-IDLE` (tải để đo công suất, ghi VCD khi chạy với `+VCD=<file>`). Chạy bằng `pd/local/meas.sh` |
| `files_spi.f`, `suites/spi.txt` | danh sách file và mã test của suite `spi` |

## Lockstep với RTL tham chiếu

`dv/lockstep/` so sánh từng chu kỳ RTL hiện tại với RTL ở một commit khác (biến `REF`, mặc định `main`), dùng khi tối ưu RTL mà phải giữ nguyên hành vi ở chân. Khi đang ở `main` mà chưa sửa RTL thì phải đặt `REF` là một commit cũ hơn, nếu không script chỉ so RTL với chính nó.

| File | Vai trò |
|------|---------|
| `tb_ls_core.sv` | `apb_uart_core` mới và cũ cạnh nhau: lệnh APB ngẫu nhiên (BAUD với `div_int` nhỏ, CFG, IER, TXDATA, CTRL start/soft_rst, đọc, địa chỉ sai), `rx` ngẫu nhiên / khung UART / nối vòng từ `tx`, `cts_n`, `presetn` giữa chừng; so mọi cổng ra |
| `tb_ls_tt.sv` | `tt_um_hust_apb_uart` mới và cũ: khung SPI 56 bit với cùng phân bố lệnh, huỷ khung, SCLK nhanh hơn đặc tả, sườn SCLK thừa, đoạn đảo chân hỗn loạn; so `uo_out`, `uio_out`, `uio_oe` |
| `tb_ls_fmax.sv` | như `tb_ls_tt.sv` nhưng chu kỳ clock đổi được (`+HALF=<ns>`), so sánh ngay trước sườn lên kế tiếp; dùng với netlist sau P&R + SDF để kiểm Fmax (`pd/local/meas.sh … fmax`) |
| `ls_ops.svh` | bộ sinh lệnh thanh ghi dùng chung |
| `run_lockstep.sh` | lấy RTL tham chiếu bằng `git show`, đổi tên module thành `*_ref`, biên dịch và chạy mọi seed |

```bash
REF=fb65615 bash dv/lockstep/run_lockstep.sh                      # so với RTL trước khi giảm diện tích, 6 seed × 2 triệu chu kỳ
bash dv/lockstep/run_lockstep.sh                                  # REF=main, dùng trên nhánh đang sửa RTL
REF=d17206f CYCLES=500000 SEEDS="1 2" bash dv/lockstep/run_lockstep.sh
```

Mỗi lần chạy in dòng `SUMMARY` (số sai khác, số chu kỳ có X ở chân ra, và các bộ đếm hoạt động: số lệnh APB, số khung TX/RX, lỗi parity/khung, soft reset, reset) và `LOCKSTEP_PASS`/`LOCKSTEP_FAIL`.

## Kết quả

Questa Sim-64 10.7c (chạy với `-novopt`), RTL ở commit `1a6fea6`:

| Suite | Seed | Kết quả | Số lần kiểm |
|-------|------|---------|-------------|
| doi (39 test) | 1, 7, 2026 | 117/117 PASS | |
| public (20 test P) | 1, 7, 2026 | 60/60 PASS | |
| plan (19 test) | 1, 7, 2026 | 57/57 PASS | 4 897 213 |
| TX-20, RX-20 (độ lệch khi truyền liên tục, 115 200 … 921 600 baud) | 1, 7, 2026 | 6/6 PASS | |
| plan_p3 (2 test) | 1 | 2/2 PASS | 201 426 |
| spi (25 test) | 1, 7, 2026 | 75/75 PASS | 9 892 |
| plan + plan_p3 + spi, `+BAUD_IDX` = 7, 8, 9 (230 400 / 460 800 / 921 600) | 1 | 3 × 46/46 PASS | |

Questa Altera Starter FPGA Edition-64 2025.2 trên Windows, RTL hiện tại, ngày 16–17/12/2026 (chi tiết từng test ở `docs/ket_qua_mo_phong.md`):

| Suite | Seed | Kết quả | Số lần kiểm |
|-------|------|---------|-------------|
| public (20 test P) | 1, 7, 2026 | 60/60 PASS | 1 697 109 |
| all = P + 108 test H mã hoá | 1, 7 | 256/256 PASS | 26 335 688 |
| doi (39 test), có `doi_checker` | 1, 7, 2026 | 117/117 PASS | 5 716 677 |
| doi (39 test), `COV=1` | 1, 7, 2026 | 117/117 PASS, độ phủ 100 % statement/branch/FSM | 5 716 677 |
| plan (21 test), có `doi_checker` | 1, 7, 2026 | 63/63 PASS | 27 145 758 |
| plan_p3 (2 test), có `doi_checker` | 1 | 2/2 PASS | 201 426 |
| spi (25 test) | 1, 7, 2026 | 75/75 PASS | 9 864 |
| lockstep `tb_ls_core` + `tb_ls_tt`, REF = `fb65615` | 1, 2, 3, 7, 42, 2026 | 12/12 PASS, 0 sai khác, 0 chu kỳ có X | 2 triệu chu kỳ mỗi lần |
| M1–M12 (12 bản RTL cài lỗi, dựng lại), test đích | 1 | 22/22 test đích FAIL đúng chỗ | |
| plan + plan_p3 + spi (48 test), `+BAUD_IDX` = 7, 8, 9 (230 400 / 460 800 / 921 600); plan, plan_p3 có `doi_checker` | 1 | 3 × 48/48 PASS | 27 201 671 |
| all (20 test P + 108 test H mã hoá) | 2026 | 128/128 PASS | 13 204 207 |

Lockstep lấy REF = `fb65615`, tức RTL ngay trước hai lần refactor giảm diện tích (`fd3d8a2`, `e841cc1`) và lần cho mọi flip-flop reset theo `presetn` (`6e83172`). Không lấy `main` vì RTL ở `main` giống hệt RTL hiện tại. Bản Starter chỉ lấy được license khi `SALT_LICENSE_FILE` có trong môi trường, nên script được gọi từ PowerShell: `$env:REF="fb65615"; & "C:\Program Files\Git\bin\bash.exe" dv/lockstep/run_lockstep.sh`. Toàn bộ mất 169 s, log ở `docs/results/lockstep_fb65615.txt`.

D1.03 phát hiện lỗi bộ đồng bộ `rx` reset về 1, khiến bộ thu nhận khung rác khi presetn thả ra giữa khung. Lỗi này đã được sửa trong `rtl/apb_uart_core.v`.

### Kiểm tra độ nhạy

RTL hiện tại PASS mọi test mới, nên đội đã kiểm tra rằng test thật sự bắt được lỗi: cài 12 lỗi vào bản sao RTL (RTL thật không sửa), mỗi lỗi đều bị ít nhất một test FAIL với thông báo đúng chỗ sai, còn bản sao không cài lỗi thì PASS. Bảng chi tiết ở mục 7 của `docs/testplan.md`.
