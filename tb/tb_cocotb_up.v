//******************************************************************************
// file:    tb_cocotb_up.v
//
// author:  JAY CONVERTINO
//
// date:    2026/11/05
//
// about:   Brief
// Test bench wrapper for cocotb
//
// license: License MIT
// Copyright 2026 Jay Convertino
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
 * uP based VGA device for 640x480@60hz and 320x200(640x400 scaled)@70hz
 *
 * Ports:
 *
 *   clk            - Clock for all devices in the core
 *   rstn           - Negative reset
 *   up_rreq        - uP bus read request
 *   up_rack        - uP bus read ack
 *   up_raddr       - uP bus read address
 *   up_rdata       - uP bus read data
 *   up_wreq        - uP bus write request
 *   up_wack        - uP bus write ack
 *   up_waddr       - uP bus write address
 *   up_wdata       - uP bus write data
 */
module tb_cocotb#(
    parameter DEFAULT_BASE_ADDR = 12'h087
  )
  (
    input   wire                                clk,
    input   wire                                rstn,
    input   wire                                up_rreq,
    output  wire                                up_rack,
    input   wire  [32-(4/2)-1:0]                up_raddr,
    output  wire  [(4*8)-1:0]                   up_rdata,
    input   wire                                up_wreq,
    output  wire                                up_wack,
    input   wire  [32-(4/2)-1:0]                up_waddr,
    input   wire  [(4*8)-1:0]                   up_wdata,
    input   wire                                s_axi_dma_vga_aclk,
    input   wire                                s_axi_dma_vga_arstn,
    output  wire  [31:0]                        s_axi_dma_vga_araddr,
    output  wire  [ 3:0]                        s_axi_dma_vga_arcache,
    output  wire  [ 7:0]                        s_axi_dma_vga_arlen,
    output  wire  [ 2:0]                        s_axi_dma_vga_arprot,
    output  wire  [ 1:0]                        s_axi_dma_vga_arid,
    input   wire                                s_axi_dma_vga_arready,
    output  wire  [ 2:0]                        s_axi_dma_vga_arsize,
    output  wire                                s_axi_dma_vga_arvalid,
    output  wire  [ 1:0]                        s_axi_dma_vga_arburst,
    input   wire  [31:0]                        s_axi_dma_vga_rdata,
    input   wire                                s_axi_dma_vga_rlast,
    output  wire                                s_axi_dma_vga_rready,
    input   wire                                s_axi_dma_vga_rvalid,
    input   wire  [ 1:0]                        s_axi_dma_vga_rid,
    input   wire                                vga_clk_25mhz,
    input   wire                                vga_rstn,
    output  wire  [ 5:0]                        vga_r,
    output  wire  [ 5:0]                        vga_g,
    output  wire  [ 5:0]                        vga_b,
    output  wire                                vga_hsync,
    output  wire                                vga_vsync,
    output  wire                                irq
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
   * Device under test, up_simple_vga
   */
  up_simple_vga #(
    .DEFAULT_BASE_ADDR(DEFAULT_BASE_ADDR)
  ) dut (
    .clk(clk),
    .rstn(rstn),
    .up_rreq(up_rreq),
    .up_rack(up_rack),
    .up_raddr(up_raddr),
    .up_rdata(up_rdata),
    .up_wreq(up_wreq),
    .up_wack(up_wack),
    .up_waddr(up_waddr),
    .up_wdata(up_wdata),
    .s_axi_dma_vga_aclk(s_axi_dma_vga_aclk),
    .s_axi_dma_vga_arstn(s_axi_dma_vga_arstn),
    .s_axi_dma_vga_araddr(s_axi_dma_vga_araddr),
    .s_axi_dma_vga_arcache(s_axi_dma_vga_arcache),
    .s_axi_dma_vga_arlen(s_axi_dma_vga_arlen),
    .s_axi_dma_vga_arprot(s_axi_dma_vga_arprot),
    .s_axi_dma_vga_arid(s_axi_dma_vga_arid),
    .s_axi_dma_vga_arready(s_axi_dma_vga_arready),
    .s_axi_dma_vga_arsize(s_axi_dma_vga_arsize),
    .s_axi_dma_vga_arvalid(s_axi_dma_vga_arvalid),
    .s_axi_dma_vga_arburst(s_axi_dma_vga_arburst),
    .s_axi_dma_vga_rdata(s_axi_dma_vga_rdata),
    .s_axi_dma_vga_rlast(s_axi_dma_vga_rlast),
    .s_axi_dma_vga_rready(s_axi_dma_vga_rready),
    .s_axi_dma_vga_rvalid(s_axi_dma_vga_rvalid),
    .s_axi_dma_vga_rid(s_axi_dma_vga_rid),
    .vga_clk_25mhz(vga_clk_25mhz),
    .vga_rstn(vga_rstn),
    .vga_r(vga_r),
    .vga_g(vga_g),
    .vga_b(vga_b),
    .vga_hsync(vga_hsync),
    .vga_vsync(vga_vsync),
    .irq(irq)
  );
  
endmodule

