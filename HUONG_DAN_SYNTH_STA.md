# Hướng dẫn tổng hợp (Yosys) và phân tích timing (OpenSTA) cho `apb_uart`

Tài liệu này hướng dẫn từng bước để **tự làm** hai cổng kiểm tra trong đặc tả:

| Cổng | Yêu cầu | Công cụ |
|---|---|---|
| G4 | 20 test công khai chạy trên **netlist Yosys** | Yosys (sky130) + Questa |
| G6 | **STA ở 40 ns, corner ss**; tương đương RTL–netlist | OpenSTA, eqy |

Mỗi phần có: **làm gì → vì sao → kiểm tra thế nào**. Phần 👉 là chỗ bạn nên tự suy nghĩ trước khi đọc tiếp.

---

## Mục lục
0. [Khái niệm cần nắm trước](#0-khái-niệm-cần-nắm-trước)
1. [Môi trường Linux (Ubuntu)](#1-môi-trường-linux-ubuntu)
2. [Cài Yosys (OSS CAD Suite)](#2-cài-yosys-oss-cad-suite)
3. [Build OpenSTA](#3-build-opensta)
4. [Lấy thư viện sky130](#4-lấy-thư-viện-sky130)
5. [Tổ chức thư mục `syn/`](#5-tổ-chức-thư-mục-syn)
6. [Tổng hợp bằng Yosys](#6-tổng-hợp-bằng-yosys)
7. [Viết ràng buộc SDC](#7-viết-ràng-buộc-sdc)
8. [Chạy OpenSTA](#8-chạy-opensta)
9. [Đọc báo cáo timing](#9-đọc-báo-cáo-timing)
10. [Chạy nhiều corner](#10-chạy-nhiều-corner)
11. [Mô phỏng netlist trên Questa (G4)](#11-mô-phỏng-netlist-trên-questa-g4)
12. [Gộp thành script `run.sh`](#12-gộp-thành-script-runsh)
13. [Checklist nộp G4/G6](#13-checklist-nộp-g4g6)
14. [Bài tập](#14-bài-tập)
15. [Lỗi hay gặp](#15-lỗi-hay-gặp)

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

## 1. Môi trường Linux (Ubuntu)

OpenSTA và các công cụ tổng hợp mã nguồn mở chạy native trên Linux.

- **Nếu bạn đã ở trên Ubuntu (chạy máy thật hoặc VM/Dual Boot):**
  Thư mục dự án hiện tại là `~/Workspace/UART_FINAL/abp_uart_spi` (tức `/home/long/Workspace/UART_FINAL/abp_uart_spi`). Bạn bỏ qua bước cài đặt WSL và chuyển thẳng sang [Mục 2](#2-cài-yosys-oss-cad-suite).

- **Nếu bạn dùng Windows và chưa có Linux:**
  1. Mở **PowerShell (Run as Administrator)**:
     ```powershell
     wsl --install -d Ubuntu-22.04
     ```
  2. Khởi động lại máy. Mở **Ubuntu** từ Start menu, đặt username/password.

- **Cập nhật hệ thống Ubuntu:**
  ```bash
  sudo apt update && sudo apt upgrade -y
  ```

- **Đi vào thư mục dự án:**
  ```bash
  cd ~/Workspace/UART_FINAL/abp_uart_spi
  ```

**Kiểm tra:** `ls rtl/` thấy các file `.v` của bạn.

> Mẹo: Có thể mở VS Code ngay trong thư mục bằng lệnh `code .`.

---

## 2. Cài Yosys (OSS CAD Suite)

`sudo apt install yosys` trên 22.04 cho bản rất cũ. Dùng **OSS CAD Suite**, có sẵn `yosys`, `eqy`, `sby`, `verilator`:

1. Vào trang Releases của `YosysHQ/oss-cad-suite-build` trên GitHub, copy link bản `oss-cad-suite-linux-x64-YYYYMMDD.tgz` mới nhất.
2. ```bash
   cd ~
   wget <link_vừa_copy>
   tar xzf oss-cad-suite-linux-x64-*.tgz
   echo 'source ~/oss-cad-suite/environment' >> ~/.bashrc
   source ~/.bashrc
   ```
3. **Kiểm tra:** `yosys -V` và `eqy --help`.

---

## 3. Build OpenSTA

1. Cài thư viện build:
   ```bash
   sudo apt install -y build-essential cmake git tcl-dev swig bison flex \
                       zlib1g-dev libeigen3-dev automake autoconf
   ```
2. OpenSTA cần thư viện **CUDD** (BDD):
   ```bash
   cd ~
   git clone https://github.com/ivmai/cudd.git
   cd cudd
   ./configure
   make -j$(nproc)
   sudo make install          # cài vào /usr/local
   ```
3. Build OpenSTA:
   ```bash
   cd ~
   git clone https://github.com/The-OpenROAD-Project/OpenSTA.git
   cd OpenSTA && mkdir build && cd build
   cmake .. -DCUDD_DIR=/usr/local
   make -j$(nproc)
   sudo make install          # tạo lệnh `sta`
   ```
4. **Kiểm tra:** gõ `sta`, thấy dấu nhắc `%`. Gõ `exit` để thoát.

👉 Nếu `cmake` báo thiếu gì (ví dụ `Could NOT find TCL`), đọc tên gói, `apt install` gói `-dev` tương ứng rồi chạy lại `cmake`.

---

## 4. Lấy thư viện sky130

Dùng **volare** để tải PDK đã đóng gói:

```bash
sudo apt install -y python3-pip
pip install volare
export PATH=$HOME/.local/bin:$PATH        # nên thêm dòng này vào ~/.bashrc
volare ls-remote --pdk sky130 | head      # xem các phiên bản
volare enable --pdk sky130 <hash>         # chọn một hash, nên trùng bản Tiny Tapeout đang dùng
```

Các file cần (đường dẫn gốc `~/.volare/sky130A/libs.ref/sky130_fd_sc_hd/`):

| File | Dùng cho |
|---|---|
| `lib/sky130_fd_sc_hd__tt_025C_1v80.lib` | Tổng hợp Yosys |
| `lib/sky130_fd_sc_hd__ss_100C_1v60.lib` | STA setup (G6) |
| `lib/sky130_fd_sc_hd__ff_n40C_1v95.lib` | STA hold |
| `verilog/sky130_fd_sc_hd.v` + `verilog/primitives.v` | Mô phỏng netlist (G4) |

👉 **Tự khám phá:** mở `tt_025C_1v80.lib`, tìm `cell ("sky130_fd_sc_hd__nand2_1")`. Xem `area`, `pin ("Y")`, `function : "!(A&B)"`, khối `timing()` với `cell_rise`/`cell_fall`: đó là bảng 2 chiều (slew vào × tải ra) mà STA nội suy.

---

## 5. Tổ chức thư mục `syn/`

```
abp_uart_spi/
├── rtl/                 # RTL của bạn
├── tb/
└── syn/
    ├── lib/             # copy các .lib và .v của sky130 vào đây (KHÔNG commit)
    ├── synth.ys         # script Yosys
    ├── apb_uart.sdc     # ràng buộc timing
    ├── sta.tcl          # script OpenSTA
    ├── run.sh           # chạy tất cả
    └── out/             # netlist, log, báo cáo (KHÔNG commit)
```

Copy thư viện vào `syn/lib/` để script dùng đường dẫn tương đối, gọn hơn:
```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
mkdir -p syn/lib syn/out
P=~/.volare/sky130A/libs.ref/sky130_fd_sc_hd
cp $P/lib/sky130_fd_sc_hd__{tt_025C_1v80,ss_100C_1v60,ff_n40C_1v95}.lib syn/lib/
cp $P/verilog/sky130_fd_sc_hd.v $P/verilog/primitives.v syn/lib/
printf 'lib/\nout/\n' > syn/.gitignore
```

---

## 6. Tổng hợp bằng Yosys

### 6.1. Script `syn/synth.ys`

```tcl
# ---- 1. Đọc RTL ----
read_verilog -sv rtl/uart_sync2.v rtl/uart_baud_gen.v
read_verilog -sv rtl/uart_tx.v rtl/uart_rx.v
read_verilog -sv rtl/apb_uart_core.v rtl/apb_uart.v

# ---- 2. Chọn top, kiểm tra hierarchy ----
hierarchy -check -top apb_uart

# ---- 3. Tổng hợp chung (chưa gắn thư viện) ----
synth -top apb_uart -flatten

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
| 1 | `read_verilog -sv` | `-sv` cho phép cú pháp SystemVerilog nhẹ. Top `apb_uart` **không** cần `spi2apb.v`, `tt_um_hust_apb_uart.v` |
| 2 | `hierarchy -check` | Báo lỗi ngay nếu thiếu module hoặc sai tên port |
| 3 | `synth -flatten` | Chạy `proc` (always → mạch), `opt`, `fsm`, `memory`, `techmap` ra cell chung `$_AND_`, `$_DFF_PN0_`…; `-flatten` gộp mọi module thành một, để tối ưu xuyên biên và STA dễ đọc |
| 4 | `dfflibmap` | `$_DFF_PN0_` (clock cạnh lên, reset thấp bất đồng bộ về 0) → `sky130_fd_sc_hd__dfrtp_1`. FF có enable được tách thành MUX + DFF |
| 5 | `abc -D 40000` | ABC chọn tổ hợp cell sao cho trễ ≤ 40000 **ps**, rồi tối ưu diện tích |
| 6 | `hilomap` | Netlist ASIC không có “1'b1” trơn, phải lấy từ cell `conb_1` |
| 7 | `stat -liberty` | In số lượng từng loại cell và **tổng diện tích µm²** |

### 6.3. Chạy

```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
yosys -l syn/out/yosys.log -s syn/synth.ys
```

### 6.4. Kiểm tra kết quả

```bash
grep -i "latch" syn/out/yosys.log          # phải KHÔNG có "Latch inferred"  (G2)
grep -i "warning" syn/out/yosys.log        # đọc từng warning, hiểu vì sao
cat syn/out/stat.txt                       # số cell, diện tích
grep -c "sky130_fd_sc_hd__df" syn/out/apb_uart_syn.v   # số flip-flop
```

👉 Tự đếm số FF bạn **mong đợi** từ RTL (thanh ghi CTRL, BAUD, TXDATA, RXDATA, bộ đếm baud, shift register, FSM state…) rồi so với số `df*` trong netlist. Lệch nhiều → có thanh ghi bị Yosys xoá (không có fanout) hoặc bị nhân bản.

👉 Mở `apb_uart_syn.v`, tìm tên một thanh ghi của bạn (ví dụ `baud_reg`). Sau `-flatten` tên còn giữ dạng `u_core.u_apb_reg.baud_reg[3]`.

---

## 7. Viết ràng buộc SDC

### 7.1. File `syn/apb_uart.sdc`

```tcl
# ===================== Clock =====================
# Một miền clock pclk, 25 MHz -> chu kỳ 40 ns (đặc tả §1)
create_clock -name pclk -period 40.0 [get_ports pclk]
# Dự phòng jitter + skew vì chưa có cây clock thật
set_clock_uncertainty 0.5 [get_clocks pclk]
set_clock_transition  0.15 [get_clocks pclk]

# ===================== Input APB =====================
# Giả định master APB dùng ~20 % chu kỳ: tín hiệu đến chân 8 ns sau cạnh clock
set_input_delay  8.0 -clock pclk [get_ports {psel penable pwrite paddr[*] pstrb[*] pwdata[*]}]

# ===================== Output =====================
# Mạch nhận bên ngoài cần dữ liệu sẵn sàng 8 ns trước cạnh clock kế tiếp
set_output_delay 8.0 -clock pclk [get_ports {pready pslverr prdata[*] tx rts_n irq}]

# ===================== Reset =====================
# presetn bất đồng bộ khi assert, nhưng khi NHẢ reset vẫn phải thoả recovery/removal
set_input_delay  8.0 -clock pclk [get_ports presetn]

# ===================== Tín hiệu bất đồng bộ =====================
# rx, cts_n đến bất kỳ lúc nào, đã qua sync2 (2 FF) -> không có ý nghĩa timing
set_false_path -from [get_ports {rx cts_n}]

# ===================== Môi trường điện =====================
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin Y [all_inputs]
set_load 0.05 [all_outputs]          ;# pF
```

### 7.2. Vì sao như vậy

- **`create_clock`:** không có lệnh này, STA không biết hạn chót → mọi đường đều *unconstrained*.
- **`set_input_delay 8`:** tín hiệu vào chân đã “tiêu” 8 ns bên ngoài chip → bên trong chỉ còn `40 − 8 − t_setup − uncertainty` ns.
- **`set_output_delay 8`:** bên ngoài cần 8 ns → đường từ FF tới chân output chỉ có `40 − 8 − uncertainty` ns.
- **Đường `psel/paddr → prdata`:** nếu `prdata` là **tổ hợp** (case theo `paddr`) thì đường này đi thẳng từ input sang output và chỉ còn `40 − 8 − 8 = 24` ns. Đây thường là đường tệ nhất của một APB slave.
- **`presetn`:** FF `dfrtp` có chân `RESET_B` bất đồng bộ. Khi nhả reset quá sát cạnh clock, FF có thể metastable → STA kiểm **recovery** (giống setup) và **removal** (giống hold). Không nên `false_path` reset nếu không có lý do.
- **`set_false_path` cho `rx`, `cts_n`:** về vật lý chúng không đồng bộ với `pclk`, nên đường từ chân đó tới FF đầu của `sync2` lúc nào cũng có thể vi phạm. Đó là lý do có `sync2`. Phân tích đường đó là vô nghĩa.
- **`set_driving_cell` / `set_load`:** cho STA biết slew của tín hiệu vào và tải ở đầu ra. Thiếu thì STA giả định slew 0, tải 0 → lạc quan.

👉 Tự hỏi: các con số 8 ns, 0.5 ns, 0.05 pF là **giả định**. Hãy ghi rõ giả định đó trong báo cáo nộp, và thử thay đổi (Bài tập 3) để thấy chúng ảnh hưởng thế nào.

---

## 8. Chạy OpenSTA

### 8.1. Chạy tay từng lệnh (nên làm lần đầu)

```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
sta
```
Rồi gõ lần lượt:
```tcl
read_liberty syn/lib/sky130_fd_sc_hd__ss_100C_1v60.lib
read_verilog syn/out/apb_uart_syn.v
link_design apb_uart
read_sdc syn/apb_uart.sdc

check_setup -verbose                    ;# có port/đường nào chưa ràng buộc không?
report_checks -path_delay max -fields {slew cap input_pins} -digits 3
report_checks -path_delay min -fields {slew cap input_pins} -digits 3
report_wns
report_tns
report_worst_slack -max
report_worst_slack -min
report_check_types -max_slew -max_capacitance -max_fanout -violators
```

Ý nghĩa:

| Lệnh | Làm gì |
|---|---|
| `read_liberty` | Nạp bảng trễ của corner ss |
| `read_verilog` + `link_design` | Nạp netlist, nối mỗi instance với cell trong `.lib` |
| `read_sdc` | Nạp ràng buộc |
| `check_setup -verbose` | Liệt kê clock thiếu, input/output chưa có delay, vòng tổ hợp… |
| `report_checks -path_delay max` | Đường **setup** tệ nhất (mặc định 1 đường) |
| `report_checks -path_delay min` | Đường **hold** tệ nhất |
| `report_wns` / `report_tns` | Tóm tắt slack âm |
| `report_check_types ... -violators` | Vi phạm điện: slew quá lớn, tải quá lớn, fanout quá lớn |

Muốn xem nhiều đường hơn:
```tcl
report_checks -path_delay max -group_path_count 10 -endpoint_path_count 1
report_checks -from [get_ports psel] -to [get_ports {prdata[*]}]
report_checks -to [get_pins */D] -path_delay max     ;# chỉ đường kết thúc ở chân D của FF
```

### 8.2. Script `syn/sta.tcl`

Khi đã hiểu, gom lại thành script:
```tcl
set LIB  syn/lib/sky130_fd_sc_hd__ss_100C_1v60.lib
set NET  syn/out/apb_uart_syn.v
set SDC  syn/apb_uart.sdc
set OUT  syn/out

read_liberty $LIB
read_verilog $NET
link_design  apb_uart
read_sdc     $SDC

check_setup -verbose                                              > $OUT/check_setup.rpt
report_checks -path_delay max -group_path_count 10 -digits 3 \
              -fields {slew cap input_pins}                       > $OUT/setup_ss.rpt
report_checks -path_delay min -group_path_count 10 -digits 3 \
              -fields {slew cap input_pins}                       > $OUT/hold_ss.rpt
report_check_types -max_slew -max_capacitance -max_fanout -violators > $OUT/drv_ss.rpt

puts "==== corner ss_100C_1v60 ===="
report_worst_slack -max
report_worst_slack -min
report_tns
```

Chạy:
```bash
sta -exit syn/sta.tcl | tee syn/out/sta.log
```
(`> file` sau một lệnh report là cú pháp chuyển hướng của OpenSTA, ghi báo cáo ra file.)

---

## 9. Đọc báo cáo timing

Dưới đây là một **ví dụ minh hoạ** về cấu trúc báo cáo; số liệu không phải của thiết kế bạn:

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
   0.840   9.700 v _124_/Y (sky130_fd_sc_hd__a21oi_1)
   ...
   0.390  12.950 ^ prdata[5] (out)
          12.950   data arrival time               <- dữ liệu thực sự đến

  40.000  40.000   clock pclk (rise edge)          <- cạnh clock kế tiếp
   0.000  40.000   clock network delay (ideal)
  -0.500  39.500   clock uncertainty
  -8.000  31.500   output external delay           <- set_output_delay
          31.500   data required time              <- hạn chót
-----------------------------------------------------------
          31.500   data required time
         -12.950   data arrival time
-----------------------------------------------------------
          18.550   slack (MET)
```

Cách đọc:
1. **Startpoint / Endpoint:** đường bắt đầu, kết thúc ở đâu (port hay `.../CLK` → `.../D` của FF).
2. **Cột Delay:** trễ của từng cell hoặc dây; **Time** là tổng cộng dồn.
3. `^` là cạnh lên, `v` là cạnh xuống.
4. **data arrival time** so với **data required time** → **slack**. `(MET)` là đạt, `(VIOLATED)` là vi phạm.
5. Báo cáo hold (`-path_delay min`) có dạng tương tự nhưng `required` là `t_hold + uncertainty`, slack = arrival − required.

👉 Trong báo cáo thật của bạn, hãy trả lời:
- Đường setup tệ nhất đi qua **module nào** (giải mã địa chỉ trong `apb_reg`? bộ cộng phân số trong `baud_gen`? FSM?)
- Có bao nhiêu **tầng cell** (logic depth)? Cell nào trễ lớn nhất, và vì sao (fanout cao? cell size `_1` yếu?)
- Đường hold tệ nhất là FF → FF nối thẳng (shift register)? Slack hold dương bao nhiêu?

---

## 10. Chạy nhiều corner

Đặc tả G6 bắt buộc **ss**. Nên chạy thêm **tt** và **ff** để hiểu và để kiểm hold:

```tcl
# syn/sta_corners.tcl
foreach corner {ss_100C_1v60 tt_025C_1v80 ff_n40C_1v95} {
    read_liberty syn/lib/sky130_fd_sc_hd__${corner}.lib
    read_verilog syn/out/apb_uart_syn.v
    link_design apb_uart
    read_sdc syn/apb_uart.sdc
    puts "==== $corner ===="
    report_worst_slack -max
    report_worst_slack -min
    report_checks -path_delay max -digits 3 > syn/out/setup_${corner}.rpt
    report_checks -path_delay min -digits 3 > syn/out/hold_${corner}.rpt
}
```

> Nếu OpenSTA báo lỗi khi nạp thư viện thứ hai cùng tên cell, chạy mỗi corner bằng một lần `sta` riêng (truyền tên corner qua biến môi trường `$::env(CORNER)`). Bản OpenSTA mới còn hỗ trợ `define_corners` + `read_liberty -corner`; tìm hiểu thêm ở `OpenSTA/doc/OpenSTA.pdf`.

Ghi kết quả thành bảng để nộp:

| Corner | WNS setup (ns) | WNS hold (ns) | Đạt? |
|---|---|---|---|
| ss_100C_1v60 | | | |
| tt_025C_1v80 | | | |
| ff_n40C_1v95 | | | |

---

## 11. Mô phỏng netlist trên Questa (G4)

G4 yêu cầu chạy lại test trên **netlist Yosys**. Bạn có thể chạy trực tiếp trên Ubuntu bằng QuestaSim cài sẵn tại `~/Workspace/questasim/bin`, hoặc chạy trên Windows nếu muốn.

### Chạy trực tiếp trên Ubuntu Linux:
```bash
cd ~/Workspace/UART_FINAL/abp_uart_spi
export PATH=~/Workspace/questasim/bin:$PATH

# Biên dịch cell sky130 và netlist Yosys
vlog -work work +define+FUNCTIONAL +define+UNIT_DELAY=#1 \
     syn/lib/primitives.v syn/lib/sky130_fd_sc_hd.v
vlog -work work syn/out/apb_uart_syn.v

# Biên dịch testbench và chạy mô phỏng
vlog -work work -sv tb/tb_smoke.sv
vsim -c -do "run -all; quit -f" work.tb_smoke
```

*(Nếu chạy trên Windows qua Git Bash / PowerShell, các lệnh `vlog` và `vsim` tương tự như trên).*

- `FUNCTIONAL`: dùng mô hình chức năng của cell, không cần file SDF.
- `UNIT_DELAY=#1`: mỗi cell trễ 1 đơn vị thời gian, tránh race giữa clock và dữ liệu.
- Netlist có **cùng tên module và port** (`apb_uart`) với RTL → testbench dùng lại nguyên.

👉 Nếu RTL pass mà netlist fail, nghi ngờ đầu tiên là: giá trị `x` sau reset (FF không có reset), `initial` trong RTL (bị Yosys bỏ qua), hoặc hành vi phụ thuộc thứ tự mô phỏng.

> G8 (GLS có SDF theo corner) cần SDF sinh ra **sau layout**, không làm ở bước này.

---

## 12. Gộp thành script `run.sh`

```bash
#!/bin/bash
# syn/run.sh: tổng hợp + STA cho apb_uart. Chạy từ thư mục UART_FINAL.
set -e
mkdir -p syn/out
yosys -q -l syn/out/yosys.log -s syn/synth.ys
grep -qi "latch inferred" syn/out/yosys.log && { echo "CÓ LATCH!"; exit 1; } || true
sta -exit syn/sta.tcl | tee syn/out/sta.log
```

```bash
chmod +x syn/run.sh
./syn/run.sh
```

> **Chú ý CRLF:** file tạo bằng VS Code trên Windows có thể mang xuống dòng `\r\n` → bash báo `$'\r': command not found`. Chỉnh góc dưới phải VS Code từ **CRLF** sang **LF**, hoặc chạy `sed -i 's/\r$//' syn/run.sh`.

---

## 13. Checklist nộp G4/G6

- [ ] `yosys.log` không có `Latch inferred`, mọi warning đã hiểu và giải thích được
- [ ] `stat.txt`: số cell, diện tích (µm²), số FF khớp với ước lượng từ RTL
- [ ] `apb_uart_syn.v` có port giống hệt RTL `apb_uart`
- [ ] 20 test công khai **pass trên netlist** (G4)
- [ ] `check_setup.rpt` sạch: không có clock, input hay output chưa ràng buộc
- [ ] Setup WNS ≥ 0 ở **ss_100C_1v60**, chu kỳ 40 ns (G6)
- [ ] Hold WNS ≥ 0 (nên kiểm ở cả ss và ff)
- [ ] `drv_ss.rpt` không vi phạm max slew / max cap / max fanout
- [ ] Ghi lại **giả định SDC** (input/output delay, uncertainty, load) trong báo cáo
- [ ] eqy: RTL ≡ netlist (G6, làm sau, xem tài liệu `eqy` trong OSS CAD Suite)

---

## 14. Bài tập

1. **Tìm Fmax:** giảm `-period` trong SDC (20, 10, 7, 5 ns…) cho đến khi slack setup âm ở ss. Fmax ≈ 1 / (chu kỳ nhỏ nhất còn đạt). Nhớ đổi cả `-D` của `abc` cho khớp, và quan sát diện tích thay đổi thế nào.
2. **False path:** bỏ dòng `set_false_path` của `rx`, `cts_n`. Đường mới nào xuất hiện? Vì sao về vật lý nó không có nghĩa?
3. **Giả định I/O:** đổi `set_input_delay`/`set_output_delay` từ 8 → 15 ns. Đường nào chuyển thành tệ nhất? Vì sao đường `paddr → prdata` nhạy với hai con số này nhất?
4. **Corner:** so sánh slack setup giữa tt và ss. Corner chậm hơn bao nhiêu phần trăm?
5. **Logic depth:** từ báo cáo, đếm số tầng cell trên đường tệ nhất. Thử viết lại RTL (ví dụ đăng ký `prdata` bằng FF) rồi so sánh. Lưu ý việc này đổi hành vi APB (trễ thêm 1 chu kỳ), nên chỉ để thử nghiệm.
6. **Không `-flatten`:** bỏ `-flatten` khỏi `synth`, so sánh diện tích. Vì sao gộp phẳng thường nhỏ hơn?

---

## 15. Lỗi hay gặp

| Triệu chứng | Nguyên nhân thường gặp | Cách xử lý |
|---|---|---|
| Yosys: `Module xxx referenced ... is not part of the design` | Thiếu file trong `read_verilog` | Thêm file, kiểm tra tên module |
| Yosys: `Latch inferred for signal ...` | `always @(*)` thiếu nhánh `else`/`default` | Gán giá trị mặc định đầu khối |
| `dfflibmap` báo không map được | Dùng FF có cả set và reset, hoặc reset cạnh lạ | Kiểm tra lại kiểu reset trong RTL |
| OpenSTA: `link_design` báo `cell ... not found` | Quên `read_liberty`, hoặc netlist tổng hợp bằng thư viện khác | Dùng cùng họ `sky130_fd_sc_hd` |
| `No paths found.` | SDC không có clock, hoặc tên port trong `get_ports` sai | Chạy `check_setup -verbose`, `get_ports *` |
| `Warning: ... unconstrained` | Thiếu `set_input_delay`/`set_output_delay` cho một số port | Bổ sung trong SDC |
| Slack hold âm ở ff | Đường FF → FF quá ngắn (shift register) | Trước layout thường do giả định; sau layout công cụ P&R sẽ chèn buffer. Ghi chú lại |
| Bash: `$'\r': command not found` | File có xuống dòng CRLF | Đổi sang LF |
| WSL rất chậm khi chạy trên `/mnt/c` | I/O qua ổ Windows chậm | Làm việc trực tiếp trong Linux `~/Workspace/UART_FINAL/abp_uart_spi` để tốc độ I/O nhanh nhất |

---

*Tài liệu tham khảo:* `yosys -h <lệnh>` (trợ giúp từng lệnh Yosys), `help <lệnh>` trong dấu nhắc `sta`, `OpenSTA/doc/OpenSTA.pdf`, đặc tả G1_APB_UART_DacTa.md §§1, 7, 8.
