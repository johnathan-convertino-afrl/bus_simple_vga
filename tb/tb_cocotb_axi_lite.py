#******************************************************************************
# file:    tb_cocotb_axi_lite.py
#
# author:  JAY CONVERTINO
#
# date:    2025/03/04
#
# about:   Brief
# Cocotb test bench
#
# license: License MIT
# Copyright 2025 Jay Convertino
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to
# deal in the Software without restriction, including without limitation the
# rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
# sell copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in
# all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
# FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
# IN THE SOFTWARE.
#
#******************************************************************************

import random
import itertools

import cocotb
from cocotb.clock import Clock
from cocotb.utils import get_sim_time
from cocotb.triggers import FallingEdge, RisingEdge, Timer, Event, ClockCycles
from cocotb.binary import BinaryValue
from cocotbext.axi import AxiLiteBus, AxiLiteMaster, AxiReadBus, AxiRamRead
import numpy as np
from PIL import GimpPaletteFile
from cocotbext.vga import VGACapture, VGATiming, VGASignals, Frame

VGA_640x480_60_25Mhz = VGATiming(
    name="640x480@60",
    h_active=640, h_front=16, h_sync=96, h_back=48,
    v_active=480, v_front=10, v_sync=2, v_back=33,
    hsync_active=0, vsync_active=0,
    pixel_clock_hz=25_000_000,
)

VGA_640x400_70_25Mhz = VGATiming(
    name="640x400@70",
    h_active=640, h_front=16, h_sync=96, h_back=48,
    v_active=400, v_front=10, v_sync=2, v_back=33,
    hsync_active=0, vsync_active=0,
    pixel_clock_hz=25_000_000,
)

GEN_IMAGE = None

GEN_PIXELS = None

GEN_PALETTE = None

# Function: random_bool
# Return a infinte cycle of random bools
#
# Returns: List
def random_bool():
  temp = []

  for x in range(0, 256):
    temp.append(bool(random.getrandbits(1)))

  return itertools.cycle(temp)

# Function: start_clock
# Start the simulation clock generator.
#
# Parameters:
#   dut - Device under test passed from cocotb test function
def start_clock(dut):
  #uP
  cocotb.start_soon(Clock(dut.aclk, 20, units="ns").start())
  #vga
  cocotb.start_soon(Clock(dut.vga_clk_25mhz, 40, units="ns").start())
  #axi dma
  cocotb.start_soon(Clock(dut.m_axi_dma_vga_aclk, 10, units="ns").start())
  
# Function: reset_dut
# Cocotb coroutine for resets, used with await to make sure system is reset.
async def reset_dut(dut):
  dut.arstn.value = 0
  dut.m_axi_dma_vga_arstn.value = 0
  dut.vga_rstn.value = 0
  await Timer(100, units="ns")
  dut.arstn.value = 1
  dut.m_axi_dma_vga_arstn.value = 1
  dut.vga_rstn.value = 1
  
# @cocotb.coroutine
async def gen_pixel_data_8bit_320(dut, color = None):
  global GEN_IMAGE
  global GEN_PIXELS
  global GEN_PALETTE

  vline  = 0
  hpixel = 0

  if(color == None):
    with open("VGA_Palette.gpl", "rb") as fp:
      GEN_PALETTE = bytearray(GimpPaletteFile.GimpPaletteFile(fp).getpalette()[0])
  else:
    GEN_PALETTE = bytearray()
  
    for i in range(0, 256):
      GEN_PALETTE.extend(bytearray(color.to_bytes(3, byteorder='big')))

  GEN_PIXELS = list(range(0, 256))

  GEN_PIXELS = GEN_PIXELS * 250

  GEN_PIXELS = bytearray(GEN_PIXELS)

  # temp = np.array([640, 400, 3])
  temp = np.zeros((400, 640, 3), np.uint8)
  #
  for i, p in enumerate(GEN_PIXELS):
    if(i%320 == 0 and i != 0):
      hpixel = 0
      vline  = vline + 1

    temp[vline*2][hpixel*2]  = np.array([GEN_PALETTE[p*3] & 0xFC, GEN_PALETTE[p*3+1] & 0xFC, GEN_PALETTE[p*3+2] & 0xFC], dtype=np.uint8)
    temp[vline*2][hpixel*2+1] = np.array([GEN_PALETTE[p*3] & 0xFC, GEN_PALETTE[p*3+1] & 0xFC, GEN_PALETTE[p*3+2] & 0xFC], dtype=np.uint8)

    temp[vline*2+1][hpixel*2]  = np.array([GEN_PALETTE[p*3] & 0xFC, GEN_PALETTE[p*3+1] & 0xFC, GEN_PALETTE[p*3+2] & 0xFC], dtype=np.uint8)
    temp[vline*2+1][hpixel*2+1] = np.array([GEN_PALETTE[p*3] & 0xFC, GEN_PALETTE[p*3+1] & 0xFC, GEN_PALETTE[p*3+2] & 0xFC], dtype=np.uint8)

    hpixel = hpixel + 1

  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

# @cocotb.coroutine
async def gen_pixel_data_16bit_320(dut):
  global GEN_IMAGE
  global GEN_PIXELS

  vline  = 0
  hpixel = 0
  
  hpixel_tcount = 0
  vline_tcount = 0

  GEN_PIXELS = []
  
  GEN_PIXELS = list(range(0, 65536))
  
  temp = np.zeros((400, 640, 3), np.uint8)

  for i in range(0, 64000, 1):
    
    if(hpixel == 320):
      hpixel = 0
      vline  = vline + 1

    temp[vline*2][hpixel*2]  = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)
    temp[vline*2][hpixel*2+1] = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)

    temp[vline*2+1][hpixel*2]  = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)
    temp[vline*2+1][hpixel*2+1] = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)

    hpixel = hpixel + 1
    
  GEN_IMAGE = Frame(temp, index=0)

  #convert to byte array
  
  temp = bytearray()
  
  for i in GEN_PIXELS:
    temp.extend(bytearray(i.to_bytes(2, byteorder='little')))
    
  GEN_PIXELS = temp


# @cocotb.coroutine
async def gen_pixel_data_16bit_640(dut):
  global GEN_IMAGE
  global GEN_PIXELS

  vline  = 0
  hpixel = 0
  
  hpixel_tcount = 0
  vline_tcount = 0

  GEN_PIXELS = []
  
  GEN_PIXELS = list(range(0, 65536))
  
  GEN_PIXELS = GEN_PIXELS * 10
  
  temp = np.zeros((480, 640, 3), np.uint8)

  for i in range(0, 307200, 1):
    
    if(hpixel == 640):
      hpixel = 0
      vline  = vline + 1

    temp[vline][hpixel]  = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)

    hpixel = hpixel + 1
    
  GEN_IMAGE = Frame(temp, index=0)
  
  #convert to byte array
  
  temp = bytearray()
  
  for i in GEN_PIXELS:
    temp.extend(bytearray(i.to_bytes(2, byteorder='little')))
    
  GEN_PIXELS = temp

# @cocotb.coroutine
async def gen_pixel_data_8bit_640(dut):
  global GEN_IMAGE
  global GEN_PIXELS
  global GEN_PALETTE

  vline  = 0
  hpixel = 0

  with open("VGA_Palette.gpl", "rb") as fp:
    GEN_PALETTE = bytearray(GimpPaletteFile.GimpPaletteFile(fp).getpalette()[0])

  GEN_PIXELS = list(range(0, 256))

  GEN_PIXELS = GEN_PIXELS * 1200

  GEN_PIXELS = bytearray(GEN_PIXELS)

  temp = np.zeros((480, 640, 3), np.uint8)
  #
  for i, p in enumerate(GEN_PIXELS):
    if(i%640 == 0 and i != 0):
      hpixel = 0
      vline  = vline + 1

    temp[vline][hpixel]  = np.array([GEN_PALETTE[p*3] & 0xFC, GEN_PALETTE[p*3+1] & 0xFC, GEN_PALETTE[p*3+2] & 0xFC], dtype=np.uint8)

    hpixel = hpixel + 1

  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

# @cocotb.coroutine
async def gen_pixel_data_disabled(dut):
  global GEN_IMAGE

  temp = np.zeros((480, 640, 3), np.uint8)

  GEN_IMAGE = Frame(temp, index=0)

# Function: test_16bit_640_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_16bit_640_default(dut):

    start_clock(dut)
    
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0).to_bytes(4, "little"))
    
    await gen_pixel_data_16bit_640(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(dut.DEFAULT_BASE_ADDR.value << 20, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_16bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
# Function: test_8bit_640_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_8bit_640_default(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000008).to_bytes(4, "little"))
    
    await gen_pixel_data_8bit_640(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(dut.DEFAULT_BASE_ADDR.value << 20, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_8bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
# Function: test_16bit_320_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_16bit_320_default(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000010).to_bytes(4, "little"))
    
    await gen_pixel_data_16bit_320(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(dut.DEFAULT_BASE_ADDR.value << 20, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x400_70_25Mhz, out_dir="frame_cap", name="320x200_16bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
# Function: test_8bit_320_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_8bit_320_default(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000018).to_bytes(4, "little"))
    
    await gen_pixel_data_8bit_320(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(dut.DEFAULT_BASE_ADDR.value << 20, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x400_70_25Mhz, out_dir="frame_cap", name="320x200_8bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)

# Function: test_blank
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_blank(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000020).to_bytes(4, "little"))
    
    await gen_pixel_data_disabled(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="blank")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
    
# Function: test_vblank_irq
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_vblank_irq(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000024).to_bytes(4, "little"))
    
    await gen_pixel_data_disabled(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    # await hsync cycles
    await ClockCycles(dut.vga_hsync, 515, rising=True)
    
    # await vblank irq
    await RisingEdge(dut.irq)
    
    result = await axil_master.read(0x8, 4)
    
    assert (int.from_bytes(result.data, "little") >> 1) & 1 == 1, "VERTICAL BLANK IS NOT ACTIVE"
    
    # await hsync cycles
    await ClockCycles(dut.vga_hsync, 35, rising=True)
    
# Function: test_vsync_irq
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_vsync_irq(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000021).to_bytes(4, "little"))
    
    await gen_pixel_data_disabled(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    # await hsync cycles
    await ClockCycles(dut.vga_hsync, 525, rising=True)
    
    # await vsync irq
    await RisingEdge(dut.irq)
    
    result = await axil_master.read(0x8, 4)
    
    assert int.from_bytes(result.data, "little") & 1 == 1, "VERTICAL SYNC IS NOT ACTIVE"

# Function: test_hsync_irq
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_hsync_irq(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000022).to_bytes(4, "little"))
    
    await gen_pixel_data_disabled(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    # await hsync
    await RisingEdge(dut.irq)
    
    result = await axil_master.read(0x8, 4)
    
    assert (int.from_bytes(result.data, "little") >> 2) & 1 == 1, "HORIZONTAL SYNC IS NOT ACTIVE"
    

# Function: test_status_dma
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_status_dma(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000000).to_bytes(4, "little"))
    
    await gen_pixel_data_disabled(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    # await vsync irq
    await RisingEdge(dut.vga_vsync)
    
    await ClockCycles(dut.aclk, 4)
    
    result = await axil_master.read(0x8, 4)
    
    assert (int.from_bytes(result.data, "little") >> 4) & 1 == 1, "DMA READ NOT ACTIVE"
    
# Function: test_status_page
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_status_page(dut):

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000000).to_bytes(4, "little"))
    
    await gen_pixel_data_disabled(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    # await hsync cycles and then some clock cycles to enter page being read mode.
    # await ClockCycles(dut.vga_hsync, 35)
    
    await ClockCycles(dut.vga_clk_25mhz, 800*35+144, rising=True)
    
    result = await axil_master.read(0x8, 4)
    
    assert (int.from_bytes(result.data, "little") >> 3) & 1 == 1, "PAGE READ NOT ACTIVE"
    
# Function: test_8bit_320_palette_swap
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_8bit_320_palette_swap(dut):
  
    GEN_VGA = None
    GEN_REG = None
    GEN_BLUE = None
    GEN_GREEN = None

    start_clock(dut)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.aclk, dut.arstn, False)

    await reset_dut(dut)

    await axil_master.write(0xC, int(0x00000018).to_bytes(4, "little"))
    
    await gen_pixel_data_8bit_320(dut)
    
    GEN_VGA = GEN_IMAGE
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi_dma_vga"), dut.m_axi_dma_vga_aclk, dut.m_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(dut.DEFAULT_BASE_ADDR.value << 20, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x400_70_25Mhz, out_dir="frame_cap", name="320x200_8bit_palette_swap")
    
    vga_cap.start()
    
    await RisingEdge(dut.vga_vsync)
    
    while(vga_cap.frame_count < 5):
      await FallingEdge(dut.vga_vsync)
      
      if(vga_cap.frame_count == 1):
        await gen_pixel_data_8bit_320(dut, 0xFF0000)
        GEN_RED = GEN_IMAGE
        
      if(vga_cap.frame_count == 2):
        await gen_pixel_data_8bit_320(dut, 0x00FF00)
        GEN_GREEN = GEN_IMAGE
        
      if(vga_cap.frame_count == 3):
        await gen_pixel_data_8bit_320(dut, 0x0000FF)
        GEN_BLUE = GEN_IMAGE
      
      for i in range(0, 256):
        await axil_master.write(0x4, (int.from_bytes(GEN_PALETTE[i*3:i*3+3], byteorder='big', signed = False) | i << 24).to_bytes(4, 'little'))
    
    frames = await vga_cap.wait_for_frames(5)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_VGA,   tolerance = 0)
    frames[1].assert_matches(GEN_VGA,   tolerance = 0)
    frames[2].assert_matches(GEN_RED,   tolerance = 0)
    frames[3].assert_matches(GEN_GREEN, tolerance = 0)
    frames[4].assert_matches(GEN_BLUE,  tolerance = 0)

# Function: in_reset
# Coroutine that is identified as a test routine. This routine tests if device stays
# in unready state when in reset.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def in_reset(dut):

    start_clock(dut)

    dut.arstn.value = 0

    await Timer(100, units="ns")

    assert dut.s_axi_arready.value.integer == 0, "s_axi_aready is 1!"
    assert dut.s_axi_wready.value.integer == 0, "s_axi_wready is 1!"

# Function: no_clock
# Coroutine that is identified as a test routine. This routine tests if no ready when clock is lost
# and device is left in reset.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def no_clock(dut):

    dut.arstn.value = 0

    await Timer(100, units="ns")

    assert dut.s_axi_arready.value.integer == 0, "s_axi_aready is 1!"
    assert dut.s_axi_wready.value.integer == 0, "s_axi_wready is 1!"
