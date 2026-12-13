# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0
#
# Test cho tt_um_hust_apb_uart: điều khiển UART qua cầu SPI -> APB.
# Chỉ dùng chân ngoài nên chạy được cả RTL lẫn netlist gate-level (GATES=yes).

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

# Chân ui_in
RX, CTS_N, CS_N, SCLK, MOSI = 0, 1, 2, 3, 4
# Chân uo_out
TX, RTS_N, MISO, TX_DONE, RX_DONE = 0, 1, 2, 3, 4

# Thanh ghi (chỉ số a = offset / 4)
TXDATA, RXDATA, CFG, CTRL, STAT, BAUD = 0, 1, 2, 3, 4, 5

SCLK_HALF = 6   # nửa chu kỳ SCLK = 6 pclk -> f_SCLK = f_pclk / 12 (yêu cầu <= /10)
BIT_CLKS = 16   # BAUD = 1 -> 16 pclk mỗi bit UART


class Pins:
    """Giữ giá trị ui_in để đổi từng bit mà không ảnh hưởng bit khác."""

    def __init__(self, dut):
        self.dut = dut
        self.val = 0

    def set(self, bit, v):
        self.val = (self.val & ~(1 << bit)) | (int(v) << bit)
        self.dut.ui_in.value = self.val


def out_bit(dut, bit):
    return (int(dut.uo_out.value) >> bit) & 1


async def spi_frame(dut, pins, mosi_bytes):
    """Gửi một khung 56 bit (mode 0, MSB trước), trả về 7 byte MISO."""
    pins.set(CS_N, 0)
    await ClockCycles(dut.clk, SCLK_HALF)
    miso = []
    for b in mosi_bytes:
        rx = 0
        for i in range(7, -1, -1):
            pins.set(MOSI, (b >> i) & 1)
            await ClockCycles(dut.clk, SCLK_HALF)
            rx = (rx << 1) | out_bit(dut, MISO)  # master lấy mẫu ở sườn lên
            pins.set(SCLK, 1)
            await ClockCycles(dut.clk, SCLK_HALF)
            pins.set(SCLK, 0)
        miso.append(rx)
    await ClockCycles(dut.clk, SCLK_HALF)
    pins.set(CS_N, 1)
    await ClockCycles(dut.clk, 2 * SCLK_HALF)
    return miso


async def reg_write(dut, pins, a, data):
    """Ghi thanh ghi, trả về pslverr."""
    miso = await spi_frame(dut, pins, [0x80 | a, 0, *data.to_bytes(4, "big"), 0])
    return miso[6] & 1


async def reg_read(dut, pins, a):
    """Đọc thanh ghi, trả về (dữ liệu, pslverr)."""
    miso = await spi_frame(dut, pins, [a, 0, 0, 0, 0, 0, 0])
    return int.from_bytes(bytes(miso[2:6]), "big"), miso[6] & 1


async def uart_capture(dut):
    """Chờ start bit trên TX, trả về byte 8N1 đã nhận."""
    for _ in range(5000):
        await ClockCycles(dut.clk, 1)
        if out_bit(dut, TX) == 0:
            break
    else:
        raise AssertionError("không thấy start bit trên TX")
    await ClockCycles(dut.clk, BIT_CLKS // 2)
    assert out_bit(dut, TX) == 0, "start bit không ổn định"
    data = 0
    for i in range(8):
        await ClockCycles(dut.clk, BIT_CLKS)
        data |= out_bit(dut, TX) << i
    await ClockCycles(dut.clk, BIT_CLKS)
    assert out_bit(dut, TX) == 1, "stop bit sai"
    return data


async def uart_send(dut, pins, byte):
    """Phát một khung 8N1 vào chân RX."""
    for bit in [0] + [(byte >> i) & 1 for i in range(8)] + [1]:
        pins.set(RX, bit)
        await ClockCycles(dut.clk, BIT_CLKS)


async def setup(dut):
    clock = Clock(dut.clk, 40, unit="ns")  # 25 MHz
    cocotb.start_soon(clock.start())
    pins = Pins(dut)
    dut.ena.value = 1
    dut.uio_in.value = 0
    pins.set(RX, 1)     # đường RX rảnh ở mức 1
    pins.set(CTS_N, 0)  # cho phép phát
    pins.set(CS_N, 1)
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)
    return pins


@cocotb.test()
async def test_reset_values(dut):
    pins = await setup(dut)
    assert await reg_read(dut, pins, STAT) == (0x01, 0)
    assert await reg_read(dut, pins, BAUD) == (0x900D, 0)
    assert out_bit(dut, TX) == 1
    assert out_bit(dut, TX_DONE) == 1


@cocotb.test()
async def test_tx(dut):
    pins = await setup(dut)
    assert await reg_write(dut, pins, BAUD, 0x0001) == 0
    assert await reg_write(dut, pins, CFG, 0x03) == 0  # 8N1
    assert await reg_write(dut, pins, TXDATA, 0x41) == 0
    cap = cocotb.start_soon(uart_capture(dut))
    assert await reg_write(dut, pins, CTRL, 0x01) == 0  # start_tx
    assert await cap == 0x41
    await ClockCycles(dut.clk, 2 * BIT_CLKS)
    assert out_bit(dut, TX_DONE) == 1


@cocotb.test()
async def test_rx(dut):
    pins = await setup(dut)
    assert await reg_write(dut, pins, BAUD, 0x0001) == 0
    assert await reg_write(dut, pins, CFG, 0x03) == 0
    await uart_send(dut, pins, 0xA5)
    await ClockCycles(dut.clk, 4)
    assert out_bit(dut, RX_DONE) == 1
    assert out_bit(dut, RTS_N) == 1  # rts_n = rx_done
    stat, _ = await reg_read(dut, pins, STAT)
    assert stat & 0x02, f"STAT = {stat:#x}, rx_done chưa bật"
    assert await reg_read(dut, pins, RXDATA) == (0xA5, 0)
    assert out_bit(dut, RX_DONE) == 0  # đọc RXDATA xoá rx_done


@cocotb.test()
async def test_pslverr(dut):
    pins = await setup(dut)
    assert await reg_write(dut, pins, STAT, 0x0) == 1    # E2: ghi thanh ghi chỉ đọc
    assert await reg_write(dut, pins, BAUD, 0x0) == 1    # E5: div_int = 0
    assert await reg_read(dut, pins, BAUD) == (0x900D, 0)
