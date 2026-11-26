//******************************************************************************
// file:    up_simple_vga.v
//
// author:  JAY CONVERTINO
//
// date:    2026/27/10
//
// about:   Brief
// uP Core for interfacing with simple vga.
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
// IN THE SOFTWARE.
//
//******************************************************************************

`timescale 1ns/100ps

/*
 * Module: up_simple_vga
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
module up_simple_vga #(
    parameter DEFAULT_BASE_ADDR = 12'h870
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
  `include "util_helper_math.vh"
  
  // Group: Register Information
  // Core has 4 registers at the 32bit offsets that follow.
  //
  //  <BASE_ADDRESS>  - h000 (0)
  //  <PALETTE_DATA>  - h004 (1)
  //  <STATUS_REG>    - h008 (2)
  //  <CONTROL_REG>   - h00C (3)

  // Register Address: BASE_ADDRESS
  // Defines the address offset for BASE_ADDRESS DATA
  // (see diagrams/reg_BASE_ADDRESS.png)
  // Valid bits are from 31:20 for write @ 1MB alignment. 
  // Read is all bits 31:20 offset, 19:15 page, 14:0 burst start address.
  localparam BASE_ADDRESS = 4'h0;
  // Register Address: PALETTE_DATA
  // Defines the address offset for GPIO PALETTE_DATA.
  // (see diagrams/reg_PALETTE_DATA.png)
  // Valid bits are from 31:0, reads the last value written.
  localparam PALETTE_DATA = 4'h1;
  // Register Address: STATUS_REG
  // Defines the address offset for STATUS_REG DATA
  // (see diagrams/reg_STATUS.png)
  // Valid bits are from 4:0, DMA READ ACTIVE, VGA BUFFER READ ACTIVE, HORIZONAL BLANK ACTIVE, VERITCAL BLANK ACTIVE, VERTICAL SYNC ACTIVE
  localparam STATUS_REG  = 4'h2;
  // Register Address: CONTROL_REG
  // Defines the address offset for CONTROL_REG.
  // (see diagrams/reg_CONTROL.png)
  // Valid bits are from 5:0,
  localparam CONTROL_REG = 4'h3;
  /* Register Bits: Control Register Bits
   *
   * IRQ_ENABLE_VSYNC             - 0,  Control register offset bit to use vsync as a interrupt.
   * IRQ_ENABLE_HSYNC             - 1,  Control register offset bit to use hsync as a interrupt.
   * IRQ_ENABLE_VBLANK            - 2,  Control register offset bit to use vblank as a interrupt.
   * MODE_8BIT                    - 3,  Control register offset bit 8 bit color palette mode
   * MODE_320P                    - 4,  Control register offset bit 320P image mode (640x400@70hz)
   * BLANK_OUTPUT_ENABLE          - 5,  Control register offset bit Disable output and display only a black image.
   */
   localparam IRQ_ENABLE_VSYNC    = 0;
   localparam IRQ_ENABLE_HSYNC    = 1;
   localparam IRQ_ENABLE_VBLANK   = 2;
   localparam MODE_8BIT           = 3;
   localparam MODE_320P           = 4;
   localparam BLANK_OUTPUT_ENABLE = 5;

  // Group: States
  // Core has 4 states.
  //
  //  <SYNC_WAIT>  - d3
  //  <AR_WAIT>    - d1
  //  <REQUEST>    - d0
  //  <BLANK_WAIT> - d2

  // State: SYNC_WAIT
  // In this state core will wait for the vsync pulse to go low to high to start first page fill.
  localparam SYNC_WAIT    = 2'd3;
  // State: AR_WAIT
  // In this state core will wait for ready for address assertion.
  localparam AR_WAIT      = 2'd1;
  // State: REQUEST
  // In this state core will make data requests till all pages are done based on VGA core usage.
  localparam REQUEST      = 2'd0;
  // State: BLANK_WAIT
  // In this state core will wait for blank to go to going back to requests
  localparam BLANK_WAIT   = 2'd2;
  
  //modes
  // 0th bit is 8bit mode active, 1s bit is 320 mode active. (both active is 13H).
  localparam MODE_VGA_640_16BIT_RGB = 2'b00; // 60Hz
  localparam MODE_VGA_320_16BIT_RGB = 2'b10; // 70Hz
  localparam MODE_VGA_640_8BIT_PRGB = 2'b01; // 60Hz
  localparam MODE_VGA_320_8BIT_PRGB = 2'b11; // 13h, 70Hz
  
  //dma request size
  localparam DMA_REQUEST_LEN  = 14'd64;
  localparam DMA_REQUEST_BITS = clogb2(DMA_REQUEST_LEN/4);
  
  //masks
  localparam ROLLOVER_MASK = 15'b011111111111111;

  //state machine register for transfers.
  reg  [ 1:0]               r_state;

  //up registers
  reg                       r_up_rack;
  reg  [(4*8)-1:0]          r_up_rdata;
  reg                       r_up_wack;

  //axi dma registers
  reg  [31:0]               r_vga_araddr;
  reg                       r_vga_arvalid;
  reg                       r_vga_rready;
  reg  [13:0]               r_vga_addr;
  reg  [31:0]               r_vga_data;
  reg                       r_vga_addr_valid;

  //interrupt
  reg                       r_irq;

  //registers
  reg   [11:0]    r_base_address;
  reg   [31:0]    r_palette_data;
  reg   [ 5:0]    r_control_reg;
  // sync reg between clk and vga_clk domains. (vga to clk).
  (* ASYNC_REG = "TRUE" *) reg   [ 3:0]    r_status_reg_sync[1:0];
  //aclk to dma
  (* ASYNC_REG = "TRUE" *) reg   [11:0]    r_base_address_sync[1:0];
  (* ASYNC_REG = "TRUE" *) reg   [ 5:0]    r_control_reg_sync[1:0];
  //dma to aclk
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_rready_sync;

  //flag registers
  reg             r_palette_valid;

  //buf reg
  reg             rr_vga_vsync;
  reg             rr_vga_hsync;
  reg             rr_vga_vblank;
  reg             rr_vga_dma_vsync;
  reg   [17-DMA_REQUEST_BITS:0]    rr_vga_addr_sync;
  //vga clk to whatever
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_vsync;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_hsync;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_vblank;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_dma_vsync;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_dma_hsync;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_dma_vblank;
  (* ASYNC_REG = "TRUE" *) reg   [ 2:0]    r_vga_dma_line_read;
  (* ASYNC_REG = "TRUE" *) reg   [17-DMA_REQUEST_BITS:0]    r_vga_addr_sync[1:0];
  
  //DMA reg
  reg             r_addr_diff;
  reg   [ 3:0]    r_page;
  reg   [15:0]    r_addr_start;
  // reg   [17-DMA_REQUEST_BITS:0]    r_addr_math;
  
  //wire connections
  //vga
  wire            w_vga_vsync;
  wire            w_vga_hsync;
  wire            w_vga_vblank;
  wire            w_vga_hblank;
  wire            w_vga_data_read_active;
  wire            w_line_read;
  //vga data
  wire  [17:0]    w_vga_addr;
  wire  [31:0]    w_vga_data;
  wire            w_vga_addr_valid;
  wire  [ 7:0]    w_vga_palette_addr;
  wire  [23:0]    w_vga_palette_data;
  wire            w_vga_palette_addr_valid;

  //dma signals, these are fixed for some.
  assign m_axi_dma_vga_araddr  = r_vga_araddr;
  assign m_axi_dma_vga_arcache = 4'b0011; //per vivado
  assign m_axi_dma_vga_arlen   = (r_vga_arvalid ? {{8-DMA_REQUEST_BITS{1'b0}},{DMA_REQUEST_BITS{1'b1}}} : 8'h00);   //64 bytes (16 beats) per transfer
  assign m_axi_dma_vga_arprot  = 3'h0;    //per vivado
  assign m_axi_dma_vga_arsize  = 3'h2;    //4 bytes per transfer
  assign m_axi_dma_vga_arid    = 2'h0;    //No ID needed, default to 0
  assign m_axi_dma_vga_arvalid = r_vga_arvalid;
  assign m_axi_dma_vga_arburst = (r_vga_arvalid ? 2'h1 : 8'h00);    // increment burst type (0, 4, 8...)
  assign m_axi_dma_vga_rready  = r_vga_rready;

  //output signals assigned to registers.
  assign up_rack   = r_up_rack;
  assign up_wack   = r_up_wack;
  assign up_rdata  = r_up_rdata;
  assign irq       = r_irq;
  //vga
  assign vga_vsync = w_vga_vsync;
  assign vga_hsync = w_vga_hsync;

  //up registers decoder
  always @(posedge clk)
  begin
    if(rstn == 1'b0)
    begin
      r_up_rack   <= 1'b0;
      r_up_wack   <= 1'b0;
      r_up_rdata  <= 32'd0;

      r_palette_valid <= 1'b0;

      r_base_address  <= DEFAULT_BASE_ADDR;
      r_palette_data  <= 32'h00000000;
      r_status_reg_sync[0] <= 1'h0;
      r_status_reg_sync[1] <= 1'h0;
      r_control_reg   <= 6'd0;
      r_vga_rready_sync <= 2'b00;

    end else begin
      r_up_rack   <= 1'b0;
      r_up_wack   <= 1'b0;
      r_up_rdata  <= r_up_rdata;
      
      r_base_address  <= r_base_address;
      r_control_reg   <= r_control_reg;

      r_up_rack <= up_rreq;

      r_palette_valid <= 1'b0;

      //register and cross clock domains for control signals.
      r_status_reg_sync[1] <= {w_vga_data_read_active, w_vga_hblank, w_vga_vblank, w_vga_vsync ^ ~r_control_reg[MODE_320P]};
      r_status_reg_sync[0] <= r_status_reg_sync[1];
      
      r_vga_rready_sync[1] <= r_vga_rready;
      r_vga_rready_sync[0] <= r_vga_rready_sync[1];

      if(up_rreq == 1'b1)
      begin

        case(up_raddr[3:0])
          BASE_ADDRESS: begin
            r_up_rdata <= {r_base_address, {20{1'b0}}};
          end
          PALETTE_DATA: begin
            r_up_rdata <= r_palette_data;
          end
          STATUS_REG: begin
            r_up_rdata <= {{27{1'b0}}, r_vga_rready_sync[0], r_status_reg_sync[0]};
          end
          CONTROL_REG: begin
            r_up_rdata <= {{26{1'b0}}, r_control_reg};
          end
          default: begin
            r_up_rdata <= 0;
          end
        endcase
      end

      r_up_wack <= up_wreq;

      if(up_wreq == 1'b1)
      begin
        case(up_waddr[11:0])
          BASE_ADDRESS: begin
            r_base_address  <= up_wdata[31:20];
          end
          PALETTE_DATA: begin
            r_palette_data  <= up_wdata;
            r_palette_valid <= 1'b1;
          end
          CONTROL_REG: begin
            r_control_reg <= up_wdata[5:0];
          end
          default: begin
          end
        endcase
      end
    end
  end

  //irq
  always @(posedge clk)
  begin
    if(rstn == 1'b0)
    begin
      r_irq <= 1'b0;

      r_vga_vsync     <= 2'b00;
      rr_vga_vsync    <= 1'b0;
      
      r_vga_hsync     <= 2'b00;
      rr_vga_hsync    <= 1'b0;
      
      r_vga_vblank    <= 2'b00;
      rr_vga_vblank   <= 1'b0;
    end else begin
      //sync between clock domains from vga clk to axi clk
      r_vga_vsync[1] <= w_vga_vsync;
      r_vga_vsync[0] <= r_vga_vsync[1];
      
      r_vga_hsync[1] <= w_vga_hsync;
      r_vga_hsync[0] <= r_vga_hsync[1];
      
      r_vga_vblank[1] <= w_vga_vblank;
      r_vga_vblank[0] <= r_vga_vblank[1];

      rr_vga_vsync <= r_vga_vsync[0];
      
      rr_vga_hsync <= r_vga_hsync[0];

      rr_vga_vblank <= r_vga_vblank[0];

      if(r_control_reg[MODE_320P])
      begin
        r_irq <= (r_vga_vsync[0]  & ~rr_vga_vsync   & r_control_reg[IRQ_ENABLE_VSYNC])
               | (~r_vga_hsync[0] & rr_vga_hsync    & r_control_reg[IRQ_ENABLE_HSYNC])
               | (r_vga_vblank[0] & ~rr_vga_vblank  & r_control_reg[IRQ_ENABLE_VBLANK]);
      end else begin
        r_irq <= (~r_vga_vsync[0] & rr_vga_vsync   & r_control_reg[IRQ_ENABLE_VSYNC])
               | (~r_vga_hsync[0] & rr_vga_hsync   & r_control_reg[IRQ_ENABLE_HSYNC])
               | (r_vga_vblank[0] & ~rr_vga_vblank & r_control_reg[IRQ_ENABLE_VBLANK]);
      end
    end
  end

  //axi dma address gen
  always @(posedge m_axi_dma_vga_aclk)
  begin
    if(m_axi_dma_vga_arstn == 1'b0)
    begin
      r_base_address_sync[0]  <= 12'd0;
      r_base_address_sync[1]  <= 12'd0;
      r_control_reg_sync[0]   <= 5'd0;
      r_control_reg_sync[1]   <= 5'd0;
      
      // r_addr_math       <= {17-DMA_REQUEST_BITS{1'b0}};
      r_addr_diff       <= 1'b0;
      
      r_state           <= SYNC_WAIT;
      
      r_page            <= 4'd0;
      r_addr_start      <= 16'd0;
      
      r_vga_araddr      <= 32'd0;
      r_vga_arvalid     <= 1'b0;
      
      r_vga_addr_sync[0]  <= {17-DMA_REQUEST_BITS{1'b0}};
      r_vga_addr_sync[1]  <= {17-DMA_REQUEST_BITS{1'b0}};
      rr_vga_addr_sync    <= {17-DMA_REQUEST_BITS{1'b0}};
      
      r_vga_dma_vblank    <= 2'b00;
      r_vga_dma_vsync     <= 2'b11;
      r_vga_dma_line_read <= 3'b000;
      
      rr_vga_dma_vsync  <= 1'b1;
    end else begin
      r_state <= r_state;
      r_page  <= r_page;
      
      r_vga_arvalid <= r_vga_arvalid;
      r_vga_araddr  <= r_vga_araddr;
      
      r_vga_dma_vblank[1] <= w_vga_vblank;
      r_vga_dma_vblank[0] <= r_vga_dma_vblank[1];
      
      r_base_address_sync[1] <= r_base_address;
      r_base_address_sync[0] <= r_base_address_sync[1];
      
      r_vga_dma_line_read[2] <= w_line_read;
      r_vga_dma_line_read[1] <= r_vga_dma_line_read[2];
      r_vga_dma_line_read[0] <= r_vga_dma_line_read[1];
      
      r_control_reg_sync[1] <= r_control_reg;
      r_control_reg_sync[0] <= r_control_reg_sync[1];
      
      r_vga_dma_vsync[1] <= w_vga_vsync;
      r_vga_dma_vsync[0] <= r_vga_dma_vsync[1];
      
      rr_vga_dma_vsync <= r_vga_dma_vsync[0];
      
      r_vga_addr_sync[1] <= w_vga_addr[17:DMA_REQUEST_BITS];
      r_vga_addr_sync[0] <= r_vga_addr_sync[1];
      
      // r_addr_math <= (r_vga_dma_vblank[0] ? {17-DMA_REQUEST_BITS{1'b0}} : r_vga_addr_sync[0] - {r_page-4'd1, r_addr_start[15:DMA_REQUEST_BITS+2]});
      
      r_addr_diff <= r_vga_addr_sync[0] != {r_page-4'd1, r_addr_start[15:DMA_REQUEST_BITS+2]};
      
      case(r_state)
        SYNC_WAIT:
        begin
          if((rr_vga_dma_vsync == r_control_reg_sync[0][MODE_320P]) && (r_vga_dma_vsync[0] == ~r_control_reg_sync[0][MODE_320P]))
          begin
            r_state <= AR_WAIT;
            
            r_vga_araddr <= {r_base_address_sync[0], r_page, r_addr_start};
            r_vga_arvalid <= 1'b1;
            
            r_addr_start <= r_addr_start + DMA_REQUEST_LEN;
          end
        end
        AR_WAIT:
        begin
          if(m_axi_dma_vga_arready)
          begin
            r_state <= (r_vga_dma_vblank[0] && (r_page > 4'd0) ? BLANK_WAIT : REQUEST);
          
            r_vga_arvalid <= 1'b0;
            r_vga_araddr  <= 32'd0;
          
            case(r_control_reg_sync[0][MODE_320P:MODE_8BIT])
            MODE_VGA_640_16BIT_RGB:
            begin
              if(r_page >= 4'd10)
              begin
                r_state  <= SYNC_WAIT;
                r_page   <= 4'd0;
              end
            end
            MODE_VGA_320_16BIT_RGB:
            begin
              if(r_page >= 4'd2)
              begin
                r_state  <= SYNC_WAIT;
                r_page   <= 4'd0;
              end
            end
            MODE_VGA_640_8BIT_PRGB:
            begin
              if(r_page >= 4'd5)
              begin
                r_state  <= SYNC_WAIT;
                r_page   <= 4'd0;
              end
            end
            MODE_VGA_320_8BIT_PRGB:
            begin
              if(r_addr_start == 16'd0)
              begin
                r_state  <= SYNC_WAIT;
                r_page   <= 4'd0;
              end
            end
            endcase
          end
        end
        BLANK_WAIT:
        begin
          r_state <= (r_vga_dma_vblank[0] ? BLANK_WAIT : REQUEST);
        end
        REQUEST:
        begin
          if(r_addr_diff && r_vga_dma_line_read[0])
          begin
            r_state <= AR_WAIT;
            
            r_vga_araddr <= {r_base_address_sync[0], r_page, r_addr_start};
            r_vga_arvalid <= 1'b1;
            
            r_addr_start <= r_addr_start + DMA_REQUEST_LEN;
            
            if((r_addr_start + DMA_REQUEST_LEN) == 16'd0)
            begin
              r_page <= r_page + 4'd1;
            end
          end
        end
        default:
        begin
          r_state <= SYNC_WAIT;
        end
      endcase
    end
  end
  
  //axi dma data read
  always @(posedge m_axi_dma_vga_aclk)
  begin
    if(m_axi_dma_vga_arstn == 1'b0)
    begin
      r_vga_rready      <= 1'b0;
      r_vga_addr        <= 14'd0;
      r_vga_data        <= 32'd0;
      r_vga_addr_valid  <= 1'b0;
    end else begin
      r_vga_rready <= 1'b1;
      
      r_vga_addr        <= r_vga_addr;
      r_vga_data        <= 32'd0;
      r_vga_addr_valid  <= 1'b0;
      
      if(r_vga_addr_valid)
      begin
        r_vga_addr  <= r_vga_addr + 14'd1;
      end
      
      if(m_axi_dma_vga_rvalid)
      begin
        r_vga_data        <= m_axi_dma_vga_rdata;
        r_vga_addr_valid  <= 1'b1;
      end
    end
  end

  dc_block_ram #(
    .RAM_DEPTH(256),
    .BYTE_WIDTH(3),
    .ADDR_WIDTH(8),
    .HEX_FILE("palette_mem.hex")
  ) inst_palette_buffer (
    .rd_clk(vga_clk_25mhz),
    .rd_rstn(vga_rstn),
    .rd_en(w_vga_palette_addr_valid),
    .rd_data(w_vga_palette_data),
    .rd_addr(w_vga_palette_addr),
    .wr_clk(clk),
    .wr_rstn(rstn),
    .wr_en(r_palette_valid),
    .wr_ben(3'b111),
    .wr_data(r_palette_data[23:0]),
    .wr_addr(r_palette_data[31:24])
  );

  dc_block_ram #(
    .RAM_DEPTH(16384),
    .BYTE_WIDTH(4),
    .ADDR_WIDTH(14)
  ) inst_frame_buffer (
    .rd_clk(vga_clk_25mhz),
    .rd_rstn(vga_rstn),
    .rd_en(w_vga_addr_valid),
    .rd_data(w_vga_data),
    .rd_addr(w_vga_addr[13:0]),
    .wr_clk(m_axi_dma_vga_aclk),
    .wr_rstn(m_axi_dma_vga_arstn),
    .wr_en(r_vga_addr_valid),
    .wr_ben(4'hF),
    .wr_data(r_vga_data),
    .wr_addr(r_vga_addr)
  );

  simple_vga inst_simple_vga
  (
    .clk(vga_clk_25mhz),
    .rstn(vga_rstn),
    .rd_addr(w_vga_addr),
    .rd_addr_valid(w_vga_addr_valid),
    .rd_data(w_vga_data),
    .palette_addr(w_vga_palette_addr),
    .palette_addr_valid(w_vga_palette_addr_valid),
    .palette_data(w_vga_palette_data),
    .vga_r(vga_r),
    .vga_g(vga_g),
    .vga_b(vga_b),
    .vga_hsync(w_vga_hsync),
    .vga_vsync(w_vga_vsync),
    .mode_8bit(r_control_reg[MODE_8BIT]),
    .mode_320p(r_control_reg[MODE_320P]),
    .enabled(~r_control_reg[BLANK_OUTPUT_ENABLE]),
    .vblank(w_vga_vblank),
    .hblank(w_vga_hblank),
    .data_read_active(w_vga_data_read_active),
    .line_read(w_line_read)
  );
endmodule
