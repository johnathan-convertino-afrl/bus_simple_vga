//******************************************************************************
// file:    tb_cocotb_up.v
//
// author:  JAY CONVERTINO
//
// date:    2025/04/01
//
// about:   Brief
// Test bench wrapper for cocotb
//
// license: License MIT
// Copyright 2025 Jay Convertino
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to
// deal in the Software without restriction, including without limitation the
// rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
// sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
// FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
// IN THE SOFTWARE.BUS_WIDTH
//
//******************************************************************************

`timescale 1ns/100ps

/*
 * Module: tb_cocotb
 *
 * Simple core with ram read interface to VGA data. Always read 4 bytes, but can
 * be set to a 8 bit mode or 16 bit color mode. 16 bit is the default for
 * Linux Framebuffer compatibility. Supports 320x200 scaled to 640x400 at 70Hz refresh.
 *
 * Ports:
 *
 *   clk                - Clock for all devices in the core
 *   rstn               - Negative reset
 *   rd_addr            - read address for pixel data
 *   rd_addr_valid      - read address for pixel data is valid.
 *   rd_data            - pixel data to read on next clock cycle from BRAM.
 *   palette_addr       - in 8 bit mode pull the color from the palette table
 *   palette_addr_valid - palette address is valid for lookup.
 *   palette_data       - A clock cycle after the palette address is asserted, valid palette data of 3 bytes (256 possible colors, R8G8B8).
 *   vga_r              - VGA 6 bit red channel.
 *   vga_g              - VGA 6 bit green channel.
 *   vga_b              - VGA 6 bit blue channel.
 *   vga_hsync          - VGA Horizontal Sync.
 *   vga_vsync          - VGA Veritcal Sync.
 *   mode_8bit          - Active high to enable 8 bit mode.
 *   mode_320p          - Active high to enable pixel doubling mode.
 *   vblank             - Active high to indicate Vertical front, back porch, and sync (display of actual pixel data and requests inactive.)
 *   hblank             - Active high to indicate Horizontal front, back porch, and sync.
 *   data_read_active   - Active high to indicate palette or read for data is active from its associated buffer.
 *   line_read          - Active high to indicate the line is being read and it is the last time it will be read for 320p
 */
module tb_cocotb #(
    parameter NUMBER_OF_FRAMES = 1
  )
  (
    input           clk,
    input           rstn,
    output  [17:0]  rd_addr,
    output          rd_addr_valid,
    input   [31:0]  rd_data,
    output  [ 7:0]  palette_addr,
    output          palette_addr_valid,
    input   [23:0]  palette_data,
    output  [ 5:0]  vga_r,
    output  [ 5:0]  vga_g,
    output  [ 5:0]  vga_b,
    output          vga_hsync,
    output          vga_vsync,
    input           mode_8bit,
    input           mode_320p,
    input           enabled,
    output          vblank,
    output          hblank,
    output          data_read_active,
    output          line_read
  );

  // fst dump command
  initial begin
    $dumpfile ("tb_cocotb.fst");
    $dumpvars (0, tb_cocotb);
    #1;
  end

  //Group: Instantiated Modules

  /*
   * Module: dut
   *
   * Device under test, simple_vga
   */

  simple_vga dut
  (
    .clk(clk),
    .rstn(rstn),
    .rd_addr(rd_addr),
    .rd_addr_valid(rd_addr_valid),
    .rd_data(rd_data),
    .palette_addr(palette_addr),
    .palette_addr_valid(palette_addr_valid),
    .palette_data(palette_data),
    .vga_r(vga_r),
    .vga_g(vga_g),
    .vga_b(vga_b),
    .vga_hsync(vga_hsync),
    .vga_vsync(vga_vsync),
    .mode_8bit(mode_8bit),
    .mode_320p(mode_320p),
    .enabled(enabled),
    .vblank(vblank),
    .hblank(hblank),
    .data_read_active(data_read_active),
    .line_read(line_read)
  );
  
endmodule

