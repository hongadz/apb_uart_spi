# Hướng dẫn tổng hợp (Yosys) và phân tích timing (OpenSTA) cho `apb_uart`

Tài liệu này hướng dẫn từng bước để **tự làm** hai cổng kiểm tra trong đặc tả:

| Cổng | Yêu cầu | Công cụ |
|---|---|---|
| G4 | 20 test công khai chạy trên **netlist Yosys** | Yosys (sky130) + QuestaSim |
| G6 | **STA ở 40 ns, corner ss**; tương đương RTL–netlist | OpenSTA, eqy |

Tài liệu đã được **chuẩn hóa chính xác theo môi trường và cấu hình máy của bạn**:
- **Hệ điều hành:** Ubuntu 24.04 LTS (x86_64) Native
- **Người dùng:** `long` (`/home/long`)
- **Thư mục dự án:** `/home/long/Workspace/UART_FINAL/abp_uart_spi` (hoặc `~/Workspace/UART_FINAL/abp_uart_spi`)
- **Simulator:** QuestaSim 10.7c Linux64 đã cài sẵn tại `/home/long/Workspace/questasim/` (đã tích hợp tự động kích hoạt license trong `~/.bashrc`)

Mỗi phần có: **làm gì → vì sao → kiểm tra thế nào**. Phần 👉 là chỗ bạn nên tự suy nghĩ trước khi đọc tiếp.

---

## Mục lục
0. [Khái niệm cần nắm trước](#0-khái-niệm-cần-nắm-trước)
1. [Môi trường hệ thống (Ubuntu 24.04 Native)](#1-môi-trường-hệ-thống-ubuntu-2404-native)
2. [Cài Yosys (OSS CAD Suite)](#2-cài-yosys-oss-cad-suite)
3. [Build OpenSTA](#3-build-opensta)
4. [Lấy thư viện sky130 bằng Volare](#4-lấy-thư-viện-sky130-bằng-volare)
5. [Tổ chức thư mục `syn/`](#5-tổ-chức-thư-mục-syn)
6. [Tổng hợp bằng Yosys](#6-tổng-hợp-bằng-yosys)
7. [Viết ràng buộc SDC](#7-viết-ràng-buộc-sdc)
8. [Chạy OpenSTA](#8-chạy-opensta)
9. [Đọc báo cáo timing](#9-đọc-báo-cáo-timing)
10. [Chạy nhiều corner](#10-chạy-nhiều-corner)
11. [Mô phỏng netlist trên QuestaSim (G4)](#11-mô-phỏng-netlist-trên-questasim-g4)
12. [Gộp thành script `run.sh`](#12-gộp-thành-script-runsh)
13. [Checklist nộp G4/G6](#13-checklist-nộp-g4g6)
14. [Bài tập](#14-bài-tập)
15. [Lỗi hay gặp trên hệ thống](#15-lỗi-hay-gặp-trên-hệ-thống)
16. [Kết quả sau layout](#16-kết-quả-sau-layout)

---

## 0. Khái niệm cần nắm trước

```
 RTL (.v) ──► Yosys ──► netlist cổng sky130 (.v) ──► OpenSTA ──► báo cáo slack
                ▲                                     ▲    ▲
          liberty tt (.lib)                 liberty ss   ràng buộc (.sdc)
```

- **Tổng hợp (synthesis):** biến `always`, `assign`, `case`… thành mạng các **cell chuẩn** có thật trong thư viện, ví dụ `sky130_fd_sc_hd__nand2_1`, `sky130_fd_sc_hd__dfrtp_1`.
- **Liberty (`.lib`):** “bảng tra” của từng cell: diện tích, công suất, chân, và **trễ theo slew vào × tải ra**. Mỗi **corner** là một file riêng:
  - `tt_025C_1v80`: typical, 25 °C, 1.80 V
  - `ss_100C_1v60`: slow-slow, nóng, áp thấp → **chậm nhất** → dùng kiểm tra **setup**
  - `ff_n40C_1v95`: fast-fast, lạnh, áp cao → **nhanh nhất** → dùng kiểm tra **hold**
- **SDC:** nói cho STA biết “luật chơi”: clock chu kỳ bao nhiêu, tín hiệu vào đến lúc nào, ra phải sẵn sàng lúc nào, đường nào bỏ qua.
- **STA (static timing analysis):** không mô phỏng, chỉ **cộng trễ** dọc theo mọi đường từ điểm đầu (FF/input) đến điểm cuối (FF/output) rồi so với hạn chót.
- **Setup:** dữ liệu phải đến FF **trước** cạnh clock kế tiếp một khoảng `t_setup`.
  `slack_setup = required − arrival`, với `required ≈ T_clk − t_setup − uncertainty`.
- **Hold:** dữ liệu mới **không được** đến quá sớm, làm hỏng giá trị FF vừa chốt.
  `slack_hold = arrival − required`, với `required ≈ t_hold + uncertainty`.
- **Slack ≥ 0** ở mọi đường → đạt. Slack âm → vi phạm.
- **WNS / TNS:** worst negative slack (đường tệ nhất) / total negative slack (tổng các slack âm).

👉 Tự hỏi: vì sao setup kiểm ở corner **ss** còn hold kiểm ở corner **ff**?

> **Lưu ý:** STA trên netlist Yosys là STA **trước layout**: clock lý tưởng (không có cây clock, skew = 0), dây nối gần như không có trễ. Kết quả thường **lạc quan** hơn sau place & route. Vì vậy cần để dư slack (gọi là *margin*) và dùng `set_clock_uncertainty`.

---

## 1. Môi trường hệ thống (Ubuntu 24.04 Native)

Máy của bạn chạy trực tiếp Ubuntu 24.04 LTS (x86_64) Native, không qua WSL:

- **Thư mục làm việc của dự án:**
  ```bash
  cd ~/Workspace/UART_FINAL/abp_uart_spi
  ```
- **Kiểm tra mã nguồn:**
  ```bash
  ls rtl/
  ```
  Bạn sẽ thấy (RTL theo phong cách FSMD, `*_ctrl` = controller, `*_dp` = datapath): `apb_uart.v`, `apb_uart_core.v`, `apb_slave.v`, `uart_regs.v`, `uart_baud_gen.v`, `uart_tx.v`, `uart_tx_ctrl.v`, `uart_tx_dp.v`, `uart_rx.v`, `uart_rx_ctrl.v`, `uart_rx_dp.v`, `sync2.v`, `spi2apb.v`, `spi2apb_ctrl.v`, `spi2apb_dp.v`, `tt_um_hust_apb_uart.v`.

- **Cập nhật hệ thống (nếu cần):**
  ```bash
  sudo apt update && sudo apt upgrade -y
  ```

---

## 2. Cài Yosys (OSS CAD Suite)

Khuyến nghị dùng **OSS CAD Suite** dựng sẵn cho Linux x64 (có đủ `yosys`, `eqy`, `sby`, `verilator`):

1. Tải bản release mới nhất về thư mục home:
   ```bash
   cd ~
   wget https://github.com/YosysHQ/oss-cad-suite-build/releases/download/2024-11-15/oss-cad-suite-linux-x64-20241115.tgz
   # Hoặc truy cập https://github.com/YosysHQ/oss-cad-suite-build/releases để lấy bản ngày mới nhất
   ```
2. Giải nén vào `~/oss-cad-suite`:
   ```bash
   tar -xzf oss-cad-suite-linux-x64-*.tgz
   ```
3. Cấu hình biến môi trường vào file `~/.bashrc`:
   ```bash
   echo 'source ~/oss-cad-suite/environment' >> ~/.bashrc
   source ~/.bashrc
   ```
4. **Kiểm tra:**
   ```bash
   yosys -V
   eqy --help
   ```

---

## 3. Build OpenSTA

Công cụ OpenSTA dùng để phân tích timing tĩnh (STA). Trên Ubuntu 24.04, thực hiện build từ nguồn:

1. Cài các gói thư viện cần thiết:
   ```bash
   sudo apt install -y build-essential cmake git tcl-dev swig bison flex \
                       zlib1g-dev libeigen3-dev automake autoconf
   ```
2. Build và cài đặt thư viện **CUDD** (BDD library cần thiết cho STA):
   ```bash
   cd ~
   git clone https://github.com/ivmai/cudd.git
   cd cudd
   # Cập nhật timestamp để tránh lỗi thiếu aclocal-1.14
   touch aclocal.m4 Makefile.in configure config.h.in Makefile
   ./configure
   touch aclocal.m4 Makefile.in configure config.h.in Makefile
   make -j$(nproc)
   sudo make install          # Cài đặt header và lib vào /usr/local
   ```
3. Clone và build **OpenSTA**:
   ```bash
   cd ~
   git clone https://github.com/The-OpenROAD-Project/OpenSTA.git
   cd OpenSTA
   mkdir build && cd build
   cmake .. -DCUDD_DIR=/usr/local -DBUILD_TESTS=OFF
   make -j$(nproc)
   sudo make install          # Cài binary sta vào /usr/local/bin/sta
   ```
4. **Kiểm tra:**
   ```bash
   sta
   ```
   Thấy dấu nhắc `%` là thành công. Gõ `exit` để thoát.

---

## 4. Lấy thư viện sky130 bằng Volare

Dùng công cụ **volare** để tải và quản lý cell chuẩn SkyWater 130nm:

1. Trên Ubuntu 24.04 (Python 3.12 áp dụng PEP 668), cài đặt volare bằng lệnh:
   ```bash
   sudo apt install -y python3-pip python3-venv
   pip install --break-system-packages volare
   ```
   *(Biến môi trường PATH trong máy bạn đã có `~/.local/bin` nên lệnh `volare` dùng được ngay).*

2. Tải PDK `sky130A`:
   ```bash
   volare ls-remote --pdk sky130 | head
   # Chọn bản PDK ổn định phổ biến (hoặc bản mới nhất):
   volare enable --pdk sky130 0fe599b2afb6708d281543108caf8310912f54af
   ```

File tải về sẽ nằm tại: `/home/long/.volare/sky130A/libs.ref/sky130_fd_sc_hd/`

Các file cần dùng:
| File | Mục đích |
|---|---|
| `lib/sky130_fd_sc_hd__tt_025C_1v80.lib` | Tổng hợp Yosys |
| `lib/sky130_fd_sc_hd__ss_100C_1v60.lib` | Phân tích setup STA (G6) |
| `lib/sky130_fd_sc_hd__ff_n40C_1v95.lib` | Phân tích hold STA |
| `verilog/sky130_fd_sc_hd.v` + `verilog/primitives.v` | Mô phỏng netlist trên QuestaSim (G4) |

---

## 5. Tổ chức thư mục `syn/`

Thư mục `syn/` trong repository của bạn đã được thiết lập sẵn như sau:

```
/home/long/Workspace/UART_FINAL/abp_uart_spi/
├── rtl/                 # Toàn bộ RTL
├── tb/                  # Testbench mô phỏng
└── syn/
    ├── lib/             # Chứa các file .lib và .v của sky130 (có trong repo)
    ├── synth.ys         # Script điều khiển Yosys tổng hợp
    ├── apb_uart.sdc     # Ràng buộc timing SDC
    ├── sta.tcl          # Script OpenSTA
    ├── run.sh           # Script chạy trọn gói Yosys + STA
    └── out/             # Chứa netlist, file log, report timing (có trong repo)
```

Repo đã có sẵn các file này. Nếu muốn lấy lại từ volare thì chép vào `syn/lib/`:
```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
mkdir -p syn/lib syn/out

P=~/.volare/sky130A/libs.ref/sky130_fd_sc_hd
cp $P/lib/sky130_fd_sc_hd__{tt_025C_1v80,ss_100C_1v60,ff_n40C_1v95}.lib syn/lib/
cp $P/verilog/sky130_fd_sc_hd.v $P/verilog/primitives.v syn/lib/
```

Kiểm tra: `ls syn/lib/` phải thấy đủ 3 file `.lib` và 2 file `.v`.

---

## 6. Tổng hợp bằng Yosys

### 6.1. Script `syn/synth.ys`

Script này đã có sẵn trong `syn/synth.ys`:

```tcl
# ---- 1. Đọc RTL ----
read_verilog -sv rtl/sync2.v rtl/uart_baud_gen.v
read_verilog -sv rtl/uart_tx_ctrl.v rtl/uart_tx_dp.v rtl/uart_tx.v
read_verilog -sv rtl/uart_rx_ctrl.v rtl/uart_rx_dp.v rtl/uart_rx.v
read_verilog -sv rtl/apb_slave.v rtl/uart_regs.v
read_verilog -sv rtl/apb_uart_core.v rtl/apb_uart.v

# ---- 2. Chọn top, kiểm tra hierarchy ----
hierarchy -check -top apb_uart

# ---- 3. Tổng hợp chung (chưa gắn thư viện) ----
synth -top apb_uart -flatten

# Dừng với lỗi nếu còn bất kỳ latch nào (Cổng G2)
select -assert-none t:$dlatch t:$adlatch t:$dlatchsr t:$_DLATCH_* t:$_DLATCHSR_*

# ---- 4. Ánh xạ flip-flop sang cell DFF sky130 ----
dfflibmap -liberty syn/lib/sky130_fd_sc_hd__tt_025C_1v80.lib

# ---- 5. Ánh xạ logic tổ hợp sang cell sky130, mục tiêu trễ 40 ns ----
abc -liberty syn/lib/sky130_fd_sc_hd__tt_025C_1v80.lib -D 40000

# ---- 6. Hằng 0/1 lấy từ cell thật, dọn dẹp ----
hilomap -hicell sky130_fd_sc_hd__conb_1 HI -locell sky130_fd_sc_hd__conb_1 LO
setundef -zero
opt_clean -purge

# ---- 7. Thống kê và ghi netlist ----
tee -o syn/out/stat.txt stat -liberty syn/lib/sky130_fd_sc_hd__tt_025C_1v80.lib
write_verilog -noattr -noexpr syn/out/apb_uart_syn.v
```

### 6.2. Giải thích từng bước

| Bước | Lệnh | Vì sao |
|---|---|---|
| 1 | `read_verilog -sv` | `-sv` đọc SystemVerilog. Module top `apb_uart` không cần `spi2apb.v` hay `tt_um_hust_apb_uart.v` |
| 2 | `hierarchy -check` | Báo lỗi ngay nếu thiếu module con hoặc sai tên port |
| 3 | `synth -flatten`, `select -assert-none` | Thực hiện `proc`, `opt`, `fsm`, `memory`, `techmap`; cờ `-flatten` gộp thành 1 module để tối ưu xuyên biên và STA dễ đọc. `select -assert-none` dừng Yosys với lỗi nếu còn latch (cổng G2) |
| 4 | `dfflibmap` | Map DFF chuẩn vào `sky130_fd_sc_hd__dfrtp_1` (clock cạnh lên, reset mức thấp bất đồng bộ) |
| 5 | `abc -D 40000` | ABC mapping logic vào cell sky130 với trễ mục tiêu ≤ 40000 **ps** (40 ns) |
| 6 | `hilomap` | Hằng số `1'b0` và `1'b1` được nối qua cell `conb_1` |
| 7 | `stat -liberty` | Báo cáo chi tiết số lượng cell và tổng diện tích silicon (µm²) |

### 6.3. Chạy tổng hợp

```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
yosys -l syn/out/yosys.log -s syn/synth.ys
```

### 6.4. Kiểm tra kết quả

```bash
grep "Latch inferred" syn/out/yosys.log    # Bắt buộc KHÔNG có dòng nào (Cổng G2); "No latch inferred" là bình thường
grep -i "warning" syn/out/yosys.log        # Rà soát warning
cat syn/out/stat.txt                       # Xem tổng diện tích µm² và danh sách cell
grep -c "sky130_fd_sc_hd__df" syn/out/apb_uart_syn.v   # Số lượng flip-flop
```

---

## 7. Viết ràng buộc SDC

### 7.1. File `syn/apb_uart.sdc`

File này đã có sẵn trong `syn/apb_uart.sdc`:

```tcl
# ===================== Clock =====================
# Miền clock pclk, tần số 25 MHz -> chu kỳ 40.0 ns (theo đặc tả §1)
create_clock -name pclk -period 40.0 [get_ports pclk]

# Dự phòng jitter + skew khi chưa có cây clock thực (clock tree)
set_clock_uncertainty 0.5 [get_clocks pclk]
set_clock_transition  0.15 [get_clocks pclk]

# ===================== Input APB =====================
# Giả định master APB tiêu tốn 8 ns bên ngoài: tín hiệu đến sau cạnh clock 8.0 ns
set_input_delay  8.0 -clock pclk [get_ports {psel penable pwrite paddr[*] pstrb[*] pwdata[*]}]

# ===================== Output =====================
# Mạch nhận ngoài cần dữ liệu sẵn sàng 8 ns trước cạnh clock kế tiếp
set_output_delay 8.0 -clock pclk [get_ports {pready pslverr prdata[*] tx rts_n irq}]

# ===================== Reset =====================
# presetn bất đồng bộ khi tích cực, nhưng khi nhả phải thỏa mãn recovery/removal
set_input_delay  8.0 -clock pclk [get_ports presetn]

# ===================== Tín hiệu bất đồng bộ =====================
# rx và cts_n được đồng bộ qua sync2 (2 FF) -> set false path
set_false_path -from [get_ports {rx cts_n}]

# ===================== Môi trường điện =====================
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin Y [all_inputs]
set_load 0.05 [all_outputs]          ;# 0.05 pF
```

### 7.2. Vì sao cấu hình như vậy?

- **`create_clock -period 40.0`:** Xác định tần số hoạt động 25 MHz (chu kỳ 40 ns) làm mốc tính timing.
- **`set_input_delay 8.0` & `set_output_delay 8.0`:** Dành 8 ns cho trễ ngoài chip ở mỗi phía, thời gian còn lại bên trong core để tính toán là `40 - 8 - 8 = 24 ns`.
- **`set_false_path -from {rx cts_n}`:** Các tín hiệu này đến bất đồng bộ từ bên ngoài và đã được khử metastable bằng `sync2` 2 tầng DFF, không cần phân tích timing setup/hold từ chân pad vào DFF đầu tiên.

---

## 8. Chạy OpenSTA

### 8.1. Kiểm tra nhanh bằng tương tác dòng lệnh

```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
sta
```
Tại dấu nhắc `%`, gõ:
```tcl
read_liberty syn/lib/sky130_fd_sc_hd__ss_100C_1v60.lib
read_verilog syn/out/apb_uart_syn.v
link_design apb_uart
read_sdc syn/apb_uart.sdc

check_setup -verbose
report_checks -path_delay max -fields {slew cap input_pins} -digits 3
report_checks -path_delay min -fields {slew cap input_pins} -digits 3
report_worst_slack -max
report_worst_slack -min
```
Gõ `exit` để thoát.

### 8.2. Chạy tự động với `syn/sta.tcl`

Nội dung script `syn/sta.tcl`:
```tcl
set LIB  syn/lib/sky130_fd_sc_hd__ss_100C_1v60.lib
set NET  syn/out/apb_uart_syn.v
set SDC  syn/apb_uart.sdc
set OUT  syn/out

read_liberty $LIB
read_verilog $NET
link_design  apb_uart
read_sdc     $SDC

check_setup -verbose                                                  > $OUT/check_setup.rpt
report_checks -path_delay max -group_path_count 10 -digits 3 \
              -fields {slew cap input_pins}                           > $OUT/setup_ss.rpt
report_checks -path_delay min -group_path_count 10 -digits 3 \
              -fields {slew cap input_pins}                           > $OUT/hold_ss.rpt
report_check_types -max_slew -max_capacitance -max_fanout -violators  > $OUT/drv_ss.rpt

puts "==== corner ss_100C_1v60 ===="
report_worst_slack -max
report_worst_slack -min
report_tns
```

Lệnh thực thi:
```bash
sta -exit syn/sta.tcl | tee syn/out/sta.log
```

---

## 9. Đọc báo cáo timing

Báo cáo setup trong `syn/out/setup_ss.rpt` có cấu trúc:

```
Startpoint: paddr[3] (input port clocked by pclk)
Endpoint:   prdata[5] (output port clocked by pclk)
Path Group: pclk
Path Type:  max

   Delay    Time   Description
-----------------------------------------------------------
   0.000   0.000   clock pclk (rise edge)
   0.000   0.000   clock network delay (ideal)
   8.000   8.000 v input external delay          <- set_input_delay
   0.210   8.210 v paddr[3] (in)
   0.650   8.860 ^ _123_/Y (sky130_fd_sc_hd__nor2_1)
   ...
   0.390  12.950 ^ prdata[5] (out)
          12.950   data arrival time               <- Thời điểm dữ liệu đến đích

  40.000  40.000   clock pclk (rise edge)          <- Cạnh clock tiếp theo
   0.000  40.000   clock network delay (ideal)
  -0.500  39.500   clock uncertainty
  -8.000  31.500   output external delay           <- set_output_delay
          31.500   data required time              <- Hạn chót dữ liệu phải đến
-----------------------------------------------------------
          31.500   data required time
         -12.950   data arrival time
-----------------------------------------------------------
          18.550   slack (MET)                     <- Slack dương -> ĐẠT
```

**Nguyên tắc đánh giá:**
- **Slack (MET):** Slack ≥ 0 → Đạt yêu cầu tần số.
- **Slack (VIOLATED):** Slack < 0 → Vi phạm timing, cần tối ưu lại logic hoặc giảm trễ.

---

## 10. Chạy nhiều corner

Tạo file `syn/sta_corners.tcl` để chạy cả 3 corner:

```tcl
foreach corner {ss_100C_1v60 tt_025C_1v80 ff_n40C_1v95} {
    puts "=================================================="
    puts "             CORNER: $corner                      "
    puts "=================================================="
    read_liberty syn/lib/sky130_fd_sc_hd__${corner}.lib
    read_verilog syn/out/apb_uart_syn.v
    link_design apb_uart
    read_sdc syn/apb_uart.sdc
    
    report_worst_slack -max
    report_worst_slack -min
    report_checks -path_delay max -digits 3 > syn/out/setup_${corner}.rpt
    report_checks -path_delay min -digits 3 > syn/out/hold_${corner}.rpt
}
```

Bảng tổng hợp nộp báo cáo:
| Corner | Nhiệt độ / Điện áp | Setup WNS (ns) | Hold WNS (ns) | Kết quả |
|---|---|---|---|---|
| `ss_100C_1v60` | 100 °C / 1.60 V (chậm nhất) | | | Đạt |
| `tt_025C_1v80` | 25 °C / 1.80 V (điển hình) | | | Đạt |
| `ff_n40C_1v95` | -40 °C / 1.95 V (nhanh nhất) | | | Đạt |

---

## 11. Mô phỏng netlist trên QuestaSim (G4)

Cổng G4 yêu cầu kiểm chứng chức năng của **netlist cổng sau tổng hợp** bằng testbench.

Trên máy của bạn:
- QuestaSim 10.7c đã được cài đặt tại `/home/long/Workspace/questasim/`.
- File license server `/home/long/Workspace/questasim/LICENSE.dat` đã được cấu hình tự động kích hoạt thông qua `~/.bashrc`.
- Lệnh `vlog` và `vsim` gọi trực tiếp trong terminal.

### Các bước thực hiện:

```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi/apb-uart-sinh-vien/public-tests

# 1. Tạo thư viện work trong run_netlist/ (run_*/ đã nằm trong .gitignore)
mkdir -p run_netlist && vlib run_netlist/work

# 2. Biên dịch cell thư viện sky130 (functional mode)
vlog -quiet -suppress 2892 -work run_netlist/work +define+FUNCTIONAL +define+UNIT_DELAY=#1 \
     ../../syn/lib/primitives.v ../../syn/lib/sky130_fd_sc_hd.v

# 3. Biên dịch netlist Yosys đã tổng hợp
vlog -quiet -work run_netlist/work ../../syn/out/apb_uart_syn.v

# 4. Biên dịch testbench của giảng viên (Questa Starter: thêm +define+NO_COVERGROUP)
vlog -sv -mfcu -quiet -work run_netlist/work -f files.f

# 5. Chạy 20 test P; mỗi test phải in một dòng "PASS <mã>"
cd run_netlist
for t in $(grep -vE '^\s*(#|$)' ../suites/public.txt | awk '{print $1}'); do
    vsim -c -quiet -suppress 2685,2718 -lib work tb_top +TEST=$t +SEED=1 \
         -do "onfinish stop; run -all; quit -f" | grep -E "^# (PASS|FAIL) "
done
```

- `-suppress 2892`: Bỏ qua lỗi "Net type was not explicitly declared" của thư viện cell sky130 (file đặt `default_nettype none`).
- `+define+FUNCTIONAL`: Bật mô hình chức năng của các cell chuẩn Sky130 (không cần SDF).
- `+define+UNIT_DELAY=#1`: Gán trễ đơn vị 1 tick cho mỗi cổng logic để tránh race condition trong mô phỏng netlist.
- Netlist giữ nguyên tên module `apb_uart` và toàn bộ port so với RTL, nên testbench tương thích hoàn toàn.
- Kết quả ngày 18/12/2026 trên Questa Starter 2025.2, seed 1: 20/20 test P PASS.

---

## 12. Gộp thành script `run.sh`

File `syn/run.sh` đã có sẵn trong thư mục dự án:

```bash
#!/bin/bash
# syn/run.sh: tổng hợp Yosys + phân tích STA cho apb_uart.
# Chạy từ thư mục gốc của dự án: ~/Workspace/UART_FINAL/abp_uart_spi
set -e

mkdir -p syn/out

echo "[1/3] Bắt đầu tổng hợp bằng Yosys..."
yosys -q -l syn/out/yosys.log -s syn/synth.ys

echo "[2/3] Kiểm tra Latch..."
# synth.ys đã dừng nếu có latch (select -assert-none); kiểm tra thêm trên netlist
if grep -qE "sky130_fd_sc_hd__(dlx|dlr|dlcl)" syn/out/apb_uart_syn.v; then
    echo "LỖI: netlist có cell latch!"
    exit 1
fi
echo "=> Netlist sạch latch."

echo "[3/3] Bắt đầu phân tích timing bằng OpenSTA..."
sta -exit syn/sta.tcl | tee syn/out/sta.log

echo "Hoàn thành! Xem kết quả chi tiết trong thư mục syn/out/"
```

Cấp quyền thực thi và chạy:
```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
chmod +x syn/run.sh
./syn/run.sh
```

---

## 13. Checklist nộp G4/G6

- [ ] `yosys.log` không có `Latch inferred`, warning đã được giải thích rõ
- [ ] `stat.txt`: Diện tích (`µm²`), số lượng cell và số lượng flip-flop khớp logic RTL
- [ ] `apb_uart_syn.v`: Port giống 100% với RTL `apb_uart.v`
- [ ] Testbench pass trên netlist mô phỏng với QuestaSim (G4)
- [ ] `check_setup.rpt` không có clock hoặc port unconstrained
- [ ] Setup WNS ≥ 0 ở corner **ss_100C_1v60**, chu kỳ 40.0 ns (25 MHz) (G6)
- [ ] Hold WNS ≥ 0 ở corner ss và ff
- [ ] `drv_ss.rpt` không vi phạm max slew, max capacitance, max fanout

---

## 14. Bài tập mở rộng

1. **Tìm Fmax:** Giảm `-period` trong SDC (ví dụ 30 ns, 20 ns, 15 ns...) cho đến khi slack setup âm ở corner ss. Tính $F_{max} \approx 1 / T_{min}$.
2. **Khảo sát False Path:** Bỏ dòng `set_false_path -from [get_ports {rx cts_n}]`, quan sát các đường timing mới xuất hiện và lý giải vì sao đường này không có ý nghĩa vật lý.
3. **Thay đổi I/O Delay:** Thử nâng `input_delay` / `output_delay` từ 8 ns lên 12 ns và phân tích sự suy giảm slack của đường `paddr -> prdata`.

---

## 15. Lỗi hay gặp trên hệ thống

| Triệu chứng | Nguyên nhân trên máy | Cách xử lý |
|---|---|---|
| `cudd` báo lỗi `aclocal-1.14: command not found` | Lệch timestamp giữa file autotools cũ khi git clone | Chạy `touch aclocal.m4 Makefile.in configure config.h.in Makefile` rồi chạy lại `make` |
| `cmake` báo lỗi `Could NOT find GTest` | CMake mặc định bật build unit test của OpenSTA | Thêm cờ `-DBUILD_TESTS=OFF`: `cmake .. -DCUDD_DIR=/usr/local -DBUILD_TESTS=OFF` |
| `pip install volare` báo lỗi `externally-managed-environment` | Cơ chế PEP 668 mặc định trên Ubuntu 24.04 | Dùng lệnh `pip install --break-system-packages volare` |
| `sta: command not found` | Chưa build hoặc chưa cài OpenSTA vào `/usr/local/bin` | Chạy lại `sudo make install` trong thư mục `~/OpenSTA/build` |
| QuestaSim báo `Cannot connect to license server` | License daemon `lmgrd` chưa khởi động | Chạy `start_questasim_license` trong terminal hoặc kiểm tra log tại `/home/long/Workspace/questasim/lmgrd.log` |
| Yosys báo `Cannot open file syn/lib/sky130...lib` | Thư mục `syn/lib/` chưa có file thư viện | Thực hiện lệnh copy file từ `~/.volare/...` vào `syn/lib/` ở [Mục 5](#5-tổ-chức-thư-mục-syn) |
| Yosys báo `Latch inferred for signal ...` | Khối `always @(*)` thiếu nhánh gán mặc định hoặc `else` | Thêm giá trị khởi tạo mặc định ở đầu khối `always` |
| Bash: `$'\r': command not found` | File script bị dính ký tự xuống dòng Windows (CRLF) | Chạy lệnh `sed -i 's/\r$//' syn/run.sh` |

---

## 16. Kết quả sau layout

Các mục 6–10 là STA **trước layout**: clock lý tưởng (skew = 0) và chưa có trễ dây. Sau khi harden wrapper `tt_um_hust_apb_uart` bằng LibreLane (sky130, ô 1×1, 25 MHz), timing được tính lại với cây clock thật và R, C ký sinh của dây (SPEF). Kết quả và file đầu ra nằm trong [pd/](pd/); bảng PPA đầy đủ ở [pd/PPA.md](pd/PPA.md).

### 16.1. Trước và sau layout khác gì

| | Trước layout (mục 8–10) | Sau layout |
|---|---|---|
| Thiết kế | `apb_uart` | `tt_um_hust_apb_uart` (`apb_uart_core` + `spi2apb` + wrapper) |
| Netlist | `syn/out/apb_uart_syn.v` (Yosys) | `pd/out/nl/tt_um_hust_apb_uart.nl.v` (sau P&R) |
| SDC | `syn/apb_uart.sdc`, uncertainty 0.5 ns | `pd/out/sdc/tt_um_hust_apb_uart.sdc` của Tiny Tapeout, uncertainty 0.25 ns, delay vào/ra vẫn 8 ns |
| Clock | Lý tưởng, skew = 0 | Cây clock thật (`set_propagated_clock`), skew khoảng 0.3 ns |
| Trễ dây | Không có | Đọc từ SPEF, 3 góc ký sinh min/nom/max |
| Buffer | Chưa có | Thêm buffer sửa hold, slew và cây clock |

Vì thiết kế và SDC khác nhau nên chỉ so sánh xu hướng, không so từng con số.

### 16.2. Chạy STA sau layout bằng OpenSTA

Dùng chính OpenSTA ở mục 3 và thư viện trong `syn/lib/`. Script có sẵn ở `pd/sta_post.tcl`:

```tcl
# STA sau layout, corner ss + ký sinh max
read_liberty syn/lib/sky130_fd_sc_hd__ss_100C_1v60.lib
read_verilog pd/out/nl/tt_um_hust_apb_uart.nl.v
link_design  tt_um_hust_apb_uart
read_spef    pd/out/spef/max/tt_um_hust_apb_uart.max.spef
read_sdc     pd/out/sdc/tt_um_hust_apb_uart.sdc

report_worst_slack -max
report_worst_slack -min
report_tns
report_clock_skew
report_check_types -max_slew -max_capacitance -violators
```

```bash
cd ~/Workspace/UART_FINAL/apb_uart_spi
sta -no_init -exit pd/sta_post.tcl
```

- Các cảnh báo `fill_*` / `tapvpwrvgnd_1 not found` là bình thường: filler và tap cell không có trong file `.lib` và không ảnh hưởng timing.
- Corner khác: đổi file `.lib` và thư mục SPEF, ví dụ `tt_025C_1v80` với `spef/nom`, `ff_n40C_1v95` với `spef/min`.
- `pd/out/spef/` không được commit (nằm trong `.gitignore`). Nếu thiếu, chép từ `tt_um_hust_apb_uart/runs/wokwi/final/spef/`.

### 16.3. Kết quả

Chạy lại bằng script trên cho số liệu khớp với báo cáo LibreLane ([pd/reports/sta_postpnr_summary.rpt](pd/reports/sta_postpnr_summary.rpt)):

| Corner | Ký sinh | Setup WNS (ns) | Hold WNS (ns) | TNS | Kết quả |
|---|---|---|---|---|---|
| `ss_100C_1v60` | max | +22.88 | +0.71 | 0 | Đạt |
| `tt_025C_1v80` | nom | +23.28 | +0.23 | 0 | Đạt |
| `ff_n40C_1v95` | min | +23.44 | +0.059 | 0 | Đạt |

LibreLane kiểm tra đủ 9 tổ hợp (3 corner cell × 3 góc ký sinh). Xấu nhất là setup +22.88 ns (`max_ss_100C_1v60`) và hold +0.059 ns (`min_ff_n40C_1v95`). Số liệu là của lần chạy ngày 18/12/2026 với RTL của `main` (RTL tối ưu lần 2) và config flow tối ưu lần 3 (cho phép cell cỡ _1 khi tổng hợp, xem [pd/PPA.md](pd/PPA.md)).

So với trước layout (`apb_uart`, corner ss, `syn/out/sta.log`):

| | Trước layout | Sau layout |
|---|---|---|
| Setup WNS (ss) | +18.80 ns | +22.88 ns |
| Hold WNS (ss) | +0.21 ns | +0.71 ns |
| Hold WNS (ff) | — | +0.059 ns |
| Max slew | Vi phạm, xấu nhất trên net `presetn` (slew 2.48 ns, giới hạn 1.5 ns) | 0 vi phạm |
| Max cap | Vi phạm ở 10 chân, xấu nhất là `presetn` (0.35 pF, giới hạn 0.21 pF) | 0 vi phạm |

Cột "Trước layout" là `syn/` chạy lại ngày 15/12/2026 bằng Yosys 0.62 và OpenSTA trong image `ghcr.io/librelane/librelane:3.0.17` (`main` chạy cùng cách: setup +19.50 ns, hold +0.21 ns). Đường setup xấu nhất trước layout là `paddr` → `pslverr` (giải mã lỗi APB trong `apb_slave`/`uart_regs`). `main` trong mục này là bản trước khi gộp nhánh `opt/rtl-area-v2` (commit `8ac26b7`); `main` hiện tại đã gồm các tối ưu đó.

Giải thích:
- **Setup tốt hơn** dù có thêm trễ dây, vì SDC của Tiny Tapeout dùng uncertainty 0.25 ns thay cho 0.5 ns, và đường xấu nhất bây giờ là `spi_cs_n` → `spi_miso` (chỉ 1.07 ns logic), không còn là đường `paddr` → `prdata` của bus APB.
- **Hold**: sau CTS skew khác 0 nên hold khó hơn. Trước khi sửa có 5 đường hold âm ở corner ff (−0.023 ns); resizer chèn 24 buffer delay nên hold đạt ở mọi corner (`main`: 153 buffer, với hold margin lớn hơn).
- **Max slew** của net reset (`presetn` trước layout, `rst_n` trong wrapper; nối tới mọi flip-flop của thiết kế, 146 cái trong wrapper) được sửa bằng cây buffer trong bước repair design. Ở lần chạy đầu vẫn còn khoảng 170 vi phạm slew ở corner ss; phải loại cell delay yếu khỏi danh sách buffer (`EXTRA_EXCLUDED_CELLS`) và bật `RUN_POST_GRT_DESIGN_REPAIR` (xem [pd/README.md](pd/README.md#cấu-hình-đã-chỉnh)).

### 16.4. Signoff

| Kiểm tra | Kết quả |
|---|---|
| Setup / hold, 9 corner | Đạt |
| Max slew / max cap | 0 / 0 |
| Max fanout | 0 (giới hạn 16) |
| DRC (Magic) | 0 lỗi |
| LVS (Netgen) | `Circuits match uniquely` |
| Antenna | 0 vi phạm |
| Test cocotb RTL và gate-level (netlist sau P&R) | 4/4 PASS |
| Công suất (25 MHz) | ss 0.21 mW, tt 0.26 mW, ff 0.31 mW (trước tối ưu, tt: 0.50 mW; xem [pd/PPA.md](pd/PPA.md#power)) |
| Diện tích | Die 17 955 µm², standard cell 8 224 µm², mật độ 49.9% (bản 15/12: 9 373 µm², 56.8%; `main` ở `8ac26b7`: 11 676 µm², 70.8%; trước lần tối ưu đầu: 13 519 µm², 82%) |
