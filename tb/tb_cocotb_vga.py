#******************************************************************************
# file:    tb_cocotb_up.py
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
from cocotb.triggers import FallingEdge, RisingEdge, Timer, Event, ReadWrite
from cocotb.binary import BinaryValue
# from PIL import Image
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
    v_active=400, v_front=12, v_sync=2, v_back=35,
    hsync_active=0, vsync_active=1,
    pixel_clock_hz=25_000_000,
)

GEN_IMAGE = None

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
  cocotb.start_soon(Clock(dut.clk, 40, units="ns").start())

# @cocotb.coroutine
async def gen_pixel_data_8bit_320(dut):
  global GEN_IMAGE

  vline  = 0
  hpixel = 0

  palette = None
  with open("VGA_Palette.gpl", "rb") as fp:
    palette = bytearray(GimpPaletteFile.GimpPaletteFile(fp).getpalette()[0])
    # no idea the 1st 3 byte element looks to be the last one, so move it.
    # for i in range(0, 3):
    #   temp = palette.pop(0)
    #   palette.append(temp)

  pixels = list(range(0, 256))

  pixels = pixels * 250

  pixles = bytearray(pixels)

  # temp = np.array([640, 400, 3])
  temp = np.zeros((400, 640, 3), np.uint8)
  #
  for i, p in enumerate(pixels):
    if(i%320 == 0 and i != 0):
      hpixel = 0
      vline  = vline + 1

    # print(f'DATA: {palette[p*3:p*3+3]} {p} {hpixel} {vline}')
    # temp[vline][hpixel*2]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)
    # temp[vline][hpixel*2+1] = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    temp[vline*2][hpixel*2]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)
    temp[vline*2][hpixel*2+1] = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    temp[vline*2+1][hpixel*2]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)
    temp[vline*2+1][hpixel*2+1] = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    hpixel = hpixel + 1

  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

  while(True):
    await RisingEdge(dut.clk)

    if dut.rd_addr_valid.value.integer:
      dut.rd_data.value = int.from_bytes(pixels[dut.rd_addr.value.integer*4:dut.rd_addr.value.integer*4+4], "little")

    if dut.palette_addr_valid.value.integer:
      dut.palette_data.value = int.from_bytes(palette[dut.palette_addr.value.integer*3:dut.palette_addr.value.integer*3+3], "big")

# Function: start_gen_pixel_data_8bit_320
# Generate pixel data for 320 modes
#
# Parameters:
#   dut - Device under test passed from cocotb test function
def start_gen_pixel_data_8bit_320(dut):
  temp = gen_pixel_data_8bit_320(dut)
  cocotb.start_soon(temp)
  return temp

# @cocotb.coroutine
async def gen_pixel_data_16bit_320(dut):
  global GEN_IMAGE

  vline  = 0
  hpixel = 0
  
  hpixel_tcount = 0
  vline_tcount = 0

  pixels = []
  
  pixels = list(range(0, 65536))
  
  temp = np.zeros((400, 640, 3), np.uint8)

  for i in range(0, 64000, 1):
    
    if(hpixel == 320):
      hpixel = 0
      vline  = vline + 1

    temp[vline*2][hpixel*2]  = np.array([(pixels[i] >> 8) & 0xF8, (pixels[i] >> 3) & 0xFC, (pixels[i] << 3) & 0xF8], dtype=np.uint8)
    temp[vline*2][hpixel*2+1] = np.array([(pixels[i] >> 8) & 0xF8, (pixels[i] >> 3) & 0xFC, (pixels[i] << 3) & 0xF8], dtype=np.uint8)

    temp[vline*2+1][hpixel*2]  = np.array([(pixels[i] >> 8) & 0xF8, (pixels[i] >> 3) & 0xFC, (pixels[i] << 3) & 0xF8], dtype=np.uint8)
    temp[vline*2+1][hpixel*2+1] = np.array([(pixels[i] >> 8) & 0xF8, (pixels[i] >> 3) & 0xFC, (pixels[i] << 3) & 0xF8], dtype=np.uint8)

    hpixel = hpixel + 1


  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

  while(True):
    await RisingEdge(dut.clk)

    if dut.rd_addr_valid.value.integer:
      dut.rd_data.value = pixels[dut.rd_addr.value.integer*2+1] << 16 | pixels[dut.rd_addr.value.integer*2]

    assert dut.palette_addr_valid.value.integer == 0, "PALETTE IS VALID"

# Function: start_gen_pixel_data_16bit_320
# Generate 16bit pixel data for 320 modes
#
# Parameters:
#   dut - Device under test passed from cocotb test function
def start_gen_pixel_data_16bit_320(dut):
  temp = gen_pixel_data_16bit_320(dut)
  cocotb.start_soon(temp)
  return temp


# @cocotb.coroutine
async def gen_pixel_data_16bit_640(dut):
  global GEN_IMAGE

  vline  = 0
  hpixel = 0
  
  hpixel_tcount = 0
  vline_tcount = 0

  pixels = []
  
  pixels = list(range(0, 65536))
  
  pixels = pixels * 10
  
  temp = np.zeros((480, 640, 3), np.uint8)

  for i in range(0, 307200, 1):
    
    if(hpixel == 640):
      hpixel = 0
      vline  = vline + 1

    temp[vline][hpixel]  = np.array([(pixels[i] >> 8) & 0xF8, (pixels[i] >> 3) & 0xFC, (pixels[i] << 3) & 0xF8], dtype=np.uint8)

    hpixel = hpixel + 1


  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

  while(True):
    await RisingEdge(dut.clk)

    if dut.rd_addr_valid.value.integer:
      dut.rd_data.value = pixels[dut.rd_addr.value.integer*2+1] << 16 | pixels[dut.rd_addr.value.integer*2]

    assert dut.palette_addr_valid.value.integer == 0, "PALETTE IS VALID"

# Function: start_gen_pixel_data_16bit_640
# Generate 16bit pixel data for 640 modes
#
# Parameters:
#   dut - Device under test passed from cocotb test function
def start_gen_pixel_data_16bit_640(dut):
  temp = gen_pixel_data_16bit_640(dut)
  cocotb.start_soon(temp)
  return temp

# @cocotb.coroutine
async def gen_pixel_data_8bit_640(dut):
  global GEN_IMAGE

  vline  = 0
  hpixel = 0

  palette = None
  with open("VGA_Palette.gpl", "rb") as fp:
    palette = bytearray(GimpPaletteFile.GimpPaletteFile(fp).getpalette()[0])
    # no idea the 1st 3 byte element looks to be the last one, so move it.
    # for i in range(0, 3):
    #   temp = palette.pop(0)
    #   palette.append(temp)

  pixels = list(range(0, 256))

  pixels = pixels * 1200

  pixles = bytearray(pixels)

  temp = np.zeros((480, 640, 3), np.uint8)
  #
  for i, p in enumerate(pixels):
    if(i%640 == 0 and i != 0):
      hpixel = 0
      vline  = vline + 1

    # print(f'DATA: {palette[p*3:p*3+3]} {p} {hpixel} {vline}')
    # temp[vline][hpixel*2]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)
    # temp[vline][hpixel*2+1] = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    temp[vline][hpixel]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    hpixel = hpixel + 1

  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

  while(True):
    await RisingEdge(dut.clk)

    if dut.rd_addr_valid.value.integer:
      dut.rd_data.value = int.from_bytes(pixels[dut.rd_addr.value.integer*4:dut.rd_addr.value.integer*4+4], "little")

    if dut.palette_addr_valid.value.integer:
      dut.palette_data.value = int.from_bytes(palette[dut.palette_addr.value.integer*3:dut.palette_addr.value.integer*3+3], "big")

# Function: start_gen_pixel_data_8bit_640
# Generate pixel data for 640 modes
#
# Parameters:
#   dut - Device under test passed from cocotb test function
def start_gen_pixel_data_8bit_640(dut):
  temp = gen_pixel_data_8bit_640(dut)
  cocotb.start_soon(temp)
  return temp

# @cocotb.coroutine
async def gen_pixel_data_disabled(dut):
  global GEN_IMAGE

  temp = np.zeros((480, 640, 3), np.uint8)

  GEN_IMAGE = Frame(temp, index=0)

  while(True):
    await RisingEdge(dut.clk)

    if dut.rd_addr_valid.value.integer:
      dut.rd_data.value = 1

    if dut.palette_addr_valid.value.integer:
      dut.palette_data.value = 255

# Function: start_gen_pixel_data_8bit_640
# Generate pixel data for 640 modes
#
# Parameters:
#   dut - Device under test passed from cocotb test function
def start_gen_pixel_data_disabled(dut):
  temp = gen_pixel_data_disabled(dut)
  cocotb.start_soon(temp)
  return temp

# Function: reset_dut
# Cocotb coroutine for resets, used with await to make sure system is reset.
async def reset_dut(dut):
  dut.rstn.value = 0
  await Timer(400, units="ns")
  dut.rstn.value = 1
  await Timer(40, units="ns")

# Function: vga_8bit_320
# Coroutine that is identified as a test routine. Output VGA using
# palette and 320x200 line doubled image at 70Hz refresh.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def vga_8bit_320(dut):

    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)

    start_clock(dut)

    dut.mode_8bit.value = 1
    dut.mode_320p.value = 1
    dut.enabled.value = 1
    dut.palette_data.value = 0
    dut.rd_data.value = 0

    await reset_dut(dut)

    start_gen_pixel_data_8bit_320(dut)

    vga_cap = VGACapture(dut.clk, SIMPLE_VGA_SIG, VGA_640x400_70_25Mhz, out_dir="frame_cap", name="320x200_8bit")

    vga_cap.start()

    frames = await vga_cap.wait_for_frames(dut.NUMBER_OF_FRAMES.value)

    vga_cap.save_gif()

    # vga_cap.stop()
    for i in range(0, dut.NUMBER_OF_FRAMES.value):
      frames[i].assert_matches(GEN_IMAGE, tolerance = 0)

# Function: vga_16bit_320
# Coroutine that is identified as a test routine. Output VGA using
# palette and 320x200 line doubled image at 70Hz refresh.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def vga_16bit_320(dut):

    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)

    start_clock(dut)

    dut.mode_8bit.value = 0
    dut.mode_320p.value = 1
    dut.enabled.value = 1
    dut.palette_data.value = 0
    dut.rd_data.value = 0

    await reset_dut(dut)

    start_gen_pixel_data_16bit_320(dut)

    vga_cap = VGACapture(dut.clk, SIMPLE_VGA_SIG, VGA_640x400_70_25Mhz, out_dir="frame_cap", name="320x200_16bit")

    vga_cap.start()

    frames = await vga_cap.wait_for_frames(dut.NUMBER_OF_FRAMES.value)

    vga_cap.save_gif()

    # vga_cap.stop()
    for i in range(0, dut.NUMBER_OF_FRAMES.value):
      frames[i].assert_matches(GEN_IMAGE, tolerance = 0)

# Function: vga_16bit_640
# Coroutine that is identified as a test routine. Output VGA using
# palette and 640x480 line doubled image at 70Hz refresh.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def vga_16bit_640(dut):

    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)

    start_clock(dut)

    dut.mode_8bit.value = 0
    dut.mode_320p.value = 0
    dut.enabled.value = 1
    dut.palette_data.value = 0
    dut.rd_data.value = 0

    await reset_dut(dut)

    start_gen_pixel_data_16bit_640(dut)

    vga_cap = VGACapture(dut.clk, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_16bit")

    vga_cap.start()

    frames = await vga_cap.wait_for_frames(dut.NUMBER_OF_FRAMES.value)

    vga_cap.save_gif()

    # vga_cap.stop()
    for i in range(0, dut.NUMBER_OF_FRAMES.value):
      frames[i].assert_matches(GEN_IMAGE, tolerance = 0)

# Function: vga_8bit_640
# Coroutine that is identified as a test routine. Output VGA using
# palette and 640x480 line doubled image at 70Hz refresh.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def vga_8bit_640(dut):

    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)

    start_clock(dut)

    dut.mode_8bit.value = 1
    dut.mode_320p.value = 0
    dut.enabled.value = 1
    dut.palette_data.value = 0
    dut.rd_data.value = 0

    await reset_dut(dut)

    start_gen_pixel_data_8bit_640(dut)

    vga_cap = VGACapture(dut.clk, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_8bit")

    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(dut.NUMBER_OF_FRAMES.value)

    vga_cap.save_gif()

    # vga_cap.stop()
    for i in range(0, dut.NUMBER_OF_FRAMES.value):
      frames[i].assert_matches(GEN_IMAGE, tolerance = 0)

# Function: vga_disabled
# Coroutine that is identified as a test routine. Output VGA using
# palette and 640x480 line doubled image at 70Hz refresh.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def vga_disabled(dut):

    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)

    start_clock(dut)

    dut.mode_8bit.value = 1
    dut.mode_320p.value = 0
    dut.enabled.value = 0
    dut.palette_data.value = 0
    dut.rd_data.value = 0

    await reset_dut(dut)

    start_gen_pixel_data_disabled(dut)

    vga_cap = VGACapture(dut.clk, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_8bit_blank")

    vga_cap.start()

    frames = await vga_cap.wait_for_frames(1)

    vga_cap.save_gif()

    # vga_cap.stop()

    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)

# Function: in_reset
# Coroutine that is identified as a test routine. This routine tests if device stays
# in unready state when in reset.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def in_reset(dut):

    start_clock(dut)

    dut.rstn.value = 0

    await Timer(1000, units="ns")

    assert dut.vblank.value.integer == 0, "vblank is 1!"
    assert dut.hblank.value.integer == 0, "hblank is 1!"

# Function: no_clock
# Coroutine that is identified as a test routine. This routine tests if no ready when clock is lost
# and device is left in reset.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def no_clock(dut):

    dut.rstn.value = 0

    await Timer(1000, units="ns")

    assert dut.vblank.value.integer == 0, "vblank is 1!"
    assert dut.hblank.value.integer == 0, "hblank is 1!"
