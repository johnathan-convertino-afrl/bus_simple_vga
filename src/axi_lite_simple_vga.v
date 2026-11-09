//******************************************************************************
//  file:     axi_lite_simple_vga.v
//
//  author:   JAY CONVERTINO
//
//  date:     2026/11/08
//
//  about:    Brief
//  AXI Lite Simple VGA core
//
//  license: License MIT
//  Copyright 2026 Jay Convertino
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to
//  deal in the Software without restriction, including without limitation the
//  rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
//  FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
//  IN THE SOFTWARE.
//******************************************************************************

`timescale 1ns/100ps

/*
 * Module: axi_lite_simple_vga
 *
 * AXI Lite based gpio device.
 *
 * Parameters:
 *
 *   DEFAULT_BASE_ADDR
 *
 * Ports:
 *
 *   aclk           - Clock for all devices in the core
 *   arstn          - Negative reset
 *   s_axi_awvalid  - Axi Lite aw valid
 *   s_axi_awaddr   - Axi Lite aw addr
 *   s_axi_awprot   - Axi Lite aw prot
 *   s_axi_awready  - Axi Lite aw ready
 *   s_axi_wvalid   - Axi Lite w valid
 *   s_axi_wdata    - Axi Lite w data
 *   s_axi_wstrb    - Axi Lite w strb
 *   s_axi_wready   - Axi Lite w ready
 *   s_axi_bvalid   - Axi Lite b valid
 *   s_axi_bresp    - Axi Lite b resp
 *   s_axi_bready   - Axi Lite b ready
 *   s_axi_arvalid  - Axi Lite ar valid
 *   s_axi_araddr   - Axi Lite ar addr
 *   s_axi_arprot   - Axi Lite ar prot
 *   s_axi_arready  - Axi Lite ar ready
 *   s_axi_rvalid   - Axi Lite r valid
 *   s_axi_rdata    - Axi Lite r data
 *   s_axi_rresp    - Axi Lite r resp
 *   s_axi_rready   - Axi Lite r ready
 *   irq            - Interrupt when data is received
 */
module axi_lite_simple_vga #(
    parameter DEFAULT_BASE_ADDR = 12'h870
  )
  (
    input   wire                                aclk,
    input   wire                                arstn,
    input   wire                                s_axi_awvalid,
    input   wire  [31:0]                        s_axi_awaddr,
    input   wire  [ 2:0]                        s_axi_awprot,
    output  wire                                s_axi_awready,
    input   wire                                s_axi_wvalid,
    input   wire  [4*8-1:0]                     s_axi_wdata,
    input   wire  [ 3:0]                        s_axi_wstrb,
    output  wire                                s_axi_wready,
    output  wire                                s_axi_bvalid,
    output  wire  [ 1:0]                        s_axi_bresp,
    input   wire                                s_axi_bready,
    input   wire                                s_axi_arvalid,
    input   wire  [31:0]                        s_axi_araddr,
    input   wire  [ 2:0]                        s_axi_arprot,
    output  wire                                s_axi_arready,
    output  wire                                s_axi_rvalid,
    output  wire  [31:0]                        s_axi_rdata,
    output  wire  [ 1:0]                        s_axi_rresp,
    input   wire                                s_axi_rready,
    input   wire                                m_axi_dma_vga_aclk,
    input   wire                                m_axi_dma_vga_arstn,
    output  wire  [31:0]                        m_axi_dma_vga_araddr,
    output  wire  [ 3:0]                        m_axi_dma_vga_arcache,
    output  wire  [ 7:0]                        m_axi_dma_vga_arlen,
    output  wire  [ 2:0]                        m_axi_dma_vga_arprot,
    output  wire  [ 1:0]                        m_axi_dma_vga_arid,
    input   wire                                m_axi_dma_vga_arready,
    output  wire  [ 2:0]                        m_axi_dma_vga_arsize,
    output  wire                                m_axi_dma_vga_arvalid,
    output  wire  [ 1:0]                        m_axi_dma_vga_arburst,
    input   wire  [31:0]                        m_axi_dma_vga_rdata,
    input   wire                                m_axi_dma_vga_rlast,
    output  wire                                m_axi_dma_vga_rready,
    input   wire                                m_axi_dma_vga_rvalid,
    input   wire  [ 1:0]                        m_axi_dma_vga_rid,
    input   wire                                vga_clk_25mhz,
    input   wire                                vga_rstn,
    output  wire  [ 5:0]                        vga_r,
    output  wire  [ 5:0]                        vga_g,
    output  wire  [ 5:0]                        vga_b,
    output  wire                                vga_hsync,
    output  wire                                vga_vsync,
    output  wire                                irq
  );

  // var: up_rreq
  // uP read bus request
  wire                      up_rreq;
  // var: up_rack
  // uP read bus acknowledge
  wire                      up_rack;
  // var: up_raddr
  // uP read bus address
  wire  [32-(4/2)-1:0] up_raddr;
  // var: up_rdata
  // uP read bus request
  wire  [31:0]              up_rdata;

  // var: up_wreq
  // uP write bus request
  wire                      up_wreq;
  // var: up_wack
  // uP write bus acknowledge
  wire                      up_wack;
  // var: up_waddr
  // uP write bus address
  wire  [32-(4/2)-1:0] up_waddr;
  // var: up_wdata
  // uP write bus data
  wire  [31:0]              up_wdata;

  //Group: Instantianted Modules

  // Module: inst_up_axi
  //
  // Module instance of up_axi for the AXI Lite bus to the uP bus.
  up_axi #(
    .AXI_ADDRESS_WIDTH(32)
  ) inst_up_axi (
    .up_rstn (arstn),
    .up_clk (aclk),
    .up_axi_awvalid(s_axi_awvalid),
    .up_axi_awaddr(s_axi_awaddr),
    .up_axi_awready(s_axi_awready),
    .up_axi_wvalid(s_axi_wvalid),
    .up_axi_wdata(s_axi_wdata),
    .up_axi_wstrb(s_axi_wstrb),
    .up_axi_wready(s_axi_wready),
    .up_axi_bvalid(s_axi_bvalid),
    .up_axi_bresp(s_axi_bresp),
    .up_axi_bready(s_axi_bready),
    .up_axi_arvalid(s_axi_arvalid),
    .up_axi_araddr(s_axi_araddr),
    .up_axi_arready(s_axi_arready),
    .up_axi_rvalid(s_axi_rvalid),
    .up_axi_rresp(s_axi_rresp),
    .up_axi_rdata(s_axi_rdata),
    .up_axi_rready(s_axi_rready),
    .up_wreq(up_wreq),
    .up_waddr(up_waddr),
    .up_wdata(up_wdata),
    .up_wack(up_wack),
    .up_rreq(up_rreq),
    .up_raddr(up_raddr),
    .up_rdata(up_rdata),
    .up_rack(up_rack)
  );

  // Module: inst_up_simple_vga
  //
  // Module instance of up_simple_vga.
  up_simple_vga #(
    .DEFAULT_BASE_ADDR(DEFAULT_BASE_ADDR)
  ) inst_up_simple_vga (
    .clk(aclk),
    .rstn(arstn),
    .up_rreq(up_rreq),
    .up_rack(up_rack),
    .up_raddr(up_raddr),
    .up_rdata(up_rdata),
    .up_wreq(up_wreq),
    .up_wack(up_wack),
    .up_waddr(up_waddr),
    .up_wdata(up_wdata),
    .m_axi_dma_vga_aclk(m_axi_dma_vga_aclk),
    .m_axi_dma_vga_arstn(m_axi_dma_vga_arstn),
    .m_axi_dma_vga_araddr(m_axi_dma_vga_araddr),
    .m_axi_dma_vga_arcache(m_axi_dma_vga_arcache),
    .m_axi_dma_vga_arlen(m_axi_dma_vga_arlen),
    .m_axi_dma_vga_arprot(m_axi_dma_vga_arprot),
    .m_axi_dma_vga_arid(m_axi_dma_vga_arid),
    .m_axi_dma_vga_arready(m_axi_dma_vga_arready),
    .m_axi_dma_vga_arsize(m_axi_dma_vga_arsize),
    .m_axi_dma_vga_arvalid(m_axi_dma_vga_arvalid),
    .m_axi_dma_vga_arburst(m_axi_dma_vga_arburst),
    .m_axi_dma_vga_rdata(m_axi_dma_vga_rdata),
    .m_axi_dma_vga_rlast(m_axi_dma_vga_rlast),
    .m_axi_dma_vga_rready(m_axi_dma_vga_rready),
    .m_axi_dma_vga_rvalid(m_axi_dma_vga_rvalid),
    .m_axi_dma_vga_rid(m_axi_dma_vga_rid),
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
