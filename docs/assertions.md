# Danh sách assertion (bước 5)

Sản phẩm bước 5 của `apb-uart-sinh-vien/HD-testplan-testbench.html`: danh sách assertion của đội, mỗi assertion ghi mục đặc tả trong chú thích. Mọi assertion chỉ dùng chân của DUT (bus APB, `tx`, `rts_n`, `irq`, hoặc chân của wrapper), không dùng tên phân cấp bên trong DUT. Nhờ vậy chúng vẫn chạy được trên các bản RTL có cài lỗi mà ban tổ chức dùng để chấm D2.

Vi phạm được đếm vào `tb_pkg::n_errors` qua `sva_fail()`, nên test có vi phạm sẽ FAIL, giống `tb_checker` của khung.

## 1. Assertion của đội cho `apb_uart` — `dv/tb/doi/doi_checker.sv`

Module `doi_checker` được gắn vào `tb_top` bằng `bind`, đặt trong module `doi_top`. Nhờ vậy không file nào của khung `public-tests/` phải sửa. Muốn bật thì chạy với hai top:

```sh
make regress SUITE=doi FILES_F=files_doi.f TOP="tb_top doi_top" SEEDS="1 7 2026"
```

Thiếu `doi_top` thì các assertion này không được gắn. Khi đã gắn, `sim.log` có dòng `doi_checker: đã gắn vào tb_top`. Lệnh `bind` không đặt ở cấp compilation unit, vì vlog sẽ báo warning vlog-2650 và Makefile coi warning là FAIL.

| Assertion | Mục | Thuộc tính |
|---|---|---|
| `ap_outputs_in_reset` | 2 | `!presetn \|-> tx && rts_n && !irq`, kiểm suốt thời gian reset. `ap_reset_outputs` của khung chỉ kiểm tại sườn lên của `presetn` |
| `ap_tx_idle_until_start` | 2, 6.1 | Từ reset tới lệnh `start_tx` hợp lệ đầu tiên, `tx` = 1 |
| `ap_rfu_read_zero` | 4, 4.4 | Lệnh đọc hợp lệ: bit rfu của từng thanh ghi bằng 0; CTRL đọc bằng 0 |
| `ap_read_ok_no_err` | 5.2 | Đọc địa chỉ hợp lệ (căn word, ≤ 0x18) thì `pslverr` = 0 |
| `ap_e1_bad_addr` | 5.2 E1 | Truy cập địa chỉ ngoài bảng hoặc không căn word thì `pslverr` = 1, cả đọc lẫn ghi |
| `ap_e2_write_ro` | 5.2 E2 | Ghi RXDATA hoặc STAT thì `pslverr` = 1, với mọi `pstrb` (SI-20) |
| `ap_e5_div_zero` | 5.2 E5 | Ghi BAUD cả lane 0 và 1 với `pwdata[11:0]` = 0 thì `pslverr` = 1 |
| `ap_soft_rst_no_err` | 5.2, 6.5 | Ghi CTRL có `pstrb[1]` = 1 và bit 8 = 1 thì `pslverr` = 0 (SI-01) |
| `ap_irq_off` | 7 | IER = 0 thì `irq` = 0, trễ tối đa 2 chu kỳ: `(ier_q == 0) \|-> ##[0:2] !irq` |

`ier_q` và cờ "đã có `start_tx`" do checker tự theo dõi từ bus: chỉ tính các lệnh ghi không bị `pslverr`, xoá khi `presetn` = 0 hoặc khi ghi `soft_rst`.

Các quy tắc E1, E2, E5 và `soft_rst` đã được đối chiếu với `RegModel::predict_err` trong `reg_model.sv` của giảng viên, để assertion không nghiêm hơn mô hình chuẩn.

**Kiểm tra assertion có bắt được lỗi.** D1.01 được chạy trên ba bản RTL cài lỗi, mỗi bản sửa một dòng:

| Lỗi cài | Assertion bắt | Thông báo đầu tiên |
|---|---|---|
| Ghi STAT không báo `pslverr` (E2) | `ap_e2_write_ro` | 6 780 ns, `SVA ap_e2_write_ro vi phạm` |
| `irq` theo `tx_done` mà bỏ qua IER | `ap_irq_off` | 260 ns, ngay sau reset |
| CFG đọc ra có bit 7 (rfu) bằng 1 | `ap_rfu_read_zero` | 380 ns, lần đọc CFG đầu tiên |

Trên RTL đúng, các suite `doi`, `plan`, `plan_p3` chạy với `doi_top` không có vi phạm nào (xem `docs/ket_qua_mo_phong.md`).

## 2. Assertion của đội cho wrapper Tiny Tapeout — `dv/tb/spi/tt_checker.sv`

Dùng trong suite `spi` (top `tb_tt_top`), chỉ chạm chân của `tt_um_hust_apb_uart`.

| Assertion | Mục | Thuộc tính |
|---|---|---|
| `ap_miso_idle` | 11 | `spi_cs_n` = 1 thì MISO = 0, kể cả trong reset |
| `ap_miso_idle_at_cs_rise` | 11 | MISO = 0 ngay 1 ns sau sườn lên của `cs_n` (che bằng chân thô, không chờ bộ đồng bộ) |
| `ap_miso_stable_sclk_high` | 11 | Mode 0: MISO không đổi trong nửa chu kỳ SCLK cao |
| `ap_uio_oe_zero` | 2 | `uio_oe` = 0 |
| `ap_uo_known` | 2 | Sau reset, `uo_out` không có X |
| `ap_uo7_const` | 2 | `uo_out[7]` (dự phòng) không đổi |
| `ap_reset_pins` | 2 | Tại sườn lên của `rst_n`: `tx` = 1, `rts_n` = 1, `irq` = 0 trên chân wrapper |

`ap_miso_idle_at_cs_rise` đã bắt lỗi M1 trong mục 7 của `docs/testplan.md`.

## 3. Assertion có sẵn của khung giảng viên — `public-tests/tb/checker.sv`

Các assertion này không phải của đội, nhưng chạy trong mọi suite dùng `tb_top`. Mục đặc tả ghi theo chú thích trong file và theo bảng ở bước 5 của file hướng dẫn.

| Assertion | Mục | Phía | Thuộc tính |
|---|---|---|---|
| `ap_pready_const` | 5.1 | completer | `pready === 1`, kể cả trong reset |
| `ap_pslverr_only_access` | 5.1 | completer | `pslverr \|-> psel && penable` |
| `ap_pslverr_zero_in_reset` | 2 | completer | `!presetn \|-> !pslverr` |
| `ap_prdata_known` | 5.1 | completer | `psel && penable \|-> !$isunknown(prdata)` |
| `ap_reset_outputs` | 2 | completer | `$rose(presetn) \|-> tx && rts_n && !irq` |
| `ap_rts_eq` | 6.4 | completer | `rts_n` khớp `rx_dis \| rx_done` của lần đọc STAT gần nhất |
| `ap_penable_after_psel` | 5.1 | master | `penable \|-> psel && $past(psel)` |
| `ap_stable_in_access` | 5.1 | master | `paddr`, `pwrite`, `pwdata`, `pstrb` ổn định từ pha setup sang pha truy cập |
| `ap_psel_hold` | 5.1 | master | `psel && !penable \|=> psel` |

`ap_rts_eq` bắt lỗi m8 (`rts_n` bỏ qua `rx_dis`) trong `docs/do_phu_va_cai_loi.md`. `ap_pready_const` FAIL ngay trên module rỗng `tb/stub/apb_uart.v`.
