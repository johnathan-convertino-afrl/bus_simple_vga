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
    parameter DEFAULT_BASE_ADDR = 12'h087
  )
  (
    input   wire                                clk,
    input   wire                                rstn,
    input   wire                                up_rreq,
    output  wire                                up_rack,
    input   wire  [32-(8/2)-1:0]                up_raddr,
    output  wire  [(8*8)-1:0]                   up_rdata,
    input   wire                                up_wreq,
    output  wire                                up_wack,
    input   wire  [32-(8/2)-1:0]                up_waddr,
    input   wire  [(8*8)-1:0]                   up_wdata,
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
  // Group: Register Information
  // Core has 4 registers at the offsets that follow.
  //
  //  <BASE_ADDRESS>  - h000
  //  <PALETTE_DATA>  - h004
  //  <STATUS_REG>    - h008
  //  <CONTROL_REG>   - h00C

  // Register Address: BASE_ADDRESS
  // Defines the address offset for BASE_ADDRESS DATA
  // (see diagrams/reg_BASE_ADDRESS.png)
  // Valid bits are from 31:20 for write @ 1MB alignment. 
  // Read is all bits 31:20 offset, 19:14 page, 13:0 burst start address.
  localparam BASE_ADDRESS = 4'h0;
  // Register Address: PALETTE_DATA
  // Defines the address offset for GPIO PALETTE_DATA.
  // (see diagrams/reg_PALETTE_DATA.png)
  // Valid bits are from 31:0, reads the last value written.
  localparam PALETTE_DATA = 4'h4;
  // Register Address: STATUS_REG
  // Defines the address offset for STATUS_REG DATA
  // (see diagrams/reg_STATUS.png)
  // Valid bits are from 3:0,
  localparam STATUS_REG  = 4'h8;
  // Register Address: CONTROL_REG
  // Defines the address offset for CONTROL_REG.
  // (see diagrams/reg_CONTROL.png)
  // Valid bits are from 3:0,
  localparam CONTROL_REG = 4'hC;
  /* Register Bits: Control Register Bits
   *
   * IRQ_ENABLE_VSYNC             - 0,  Control register offset bit to use vsync as a interrupt
   * IRQ_ENABLE_HSYNC             - 1,  Control register offset bit to use hsync as a interrupt
   * MODE_8BIT                    - 2,  Control register offset bit 8 bit color palette mode
   * MODE_320P                    - 3,  Control register offset bit 320P image mode (640x400@70hz)
   * BLANK_OUTPUT_ENABLE          - 4,  Control register offset bit Disable output and display only a black image.
   */
   localparam IRQ_ENABLE_VSYNC    = 0;
   localparam IRQ_ENABLE_HSYNC    = 1;
   localparam MODE_8BIT           = 2;
   localparam MODE_320P           = 3;
   localparam BLANK_OUTPUT_ENABLE = 4;

  // Group: States
  // Core has 4 states.
  //
  //  <IDLE>       - d3
  //  <ADDR_WAIT>  - d2
  //  <TRANSFER>   - d0
  //  <ERROR>      - d1

  // State: IDLE
  // In this state core will wait for the buffer to be ready for a full 16KB read of data.
  localparam IDLE       = 2'd3;
  // State: ADDR_WAIT
  // In this state core will wait for the read address to be accepted.
  localparam ADDR_WAIT  = 2'd2;
  // State: TRANSFER
  // In this state core will transfer data from the rdata bus.
  localparam TRANSFER   = 2'd0;
  // State: ERROR
  // In this state core is in a error state, should not be reached.
  localparam ERROR      = 2'd1;
  
  //modes
  // 0th bit is 8bit mode active, 1s bit is 320 mode active. (both active is 13H).
  localparam MODE_VGA_640_16BIT_RGB = 2'b00; // 60Hz
  localparam MODE_VGA_320_16BIT_RGB = 2'b10; // 70Hz
  localparam MODE_VGA_640_8BIT_PRGB = 2'b01; // 60Hz
  localparam MODE_VGA_320_8BIT_PRGB = 2'b11; // 13h, 70Hz
  
  //masks
  localparam ROLLOVER_MASK = 15'b011111111111111;

  //state machine register for transfers.
  reg  [ 1:0]               r_state;

  //up registers
  reg                       r_up_rack;
  reg  [(8*8)-1:0]          r_up_rdata;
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
  reg   [ 4:0]    r_control_reg;
  // sync reg between clk and vga_clk domains. (vga to clk).
  (* ASYNC_REG = "TRUE" *) reg   [ 3:0]    r_status_reg_sync[1:0];
  //aclk to dma
  (* ASYNC_REG = "TRUE" *) reg   [11:0]    r_base_address_sync[1:0];
  (* ASYNC_REG = "TRUE" *) reg   [ 4:0]    r_control_reg_sync[1:0];

  //flag registers
  reg             r_palette_valid;

  //buf reg
  reg             rr_vga_vsync;
  reg             rr_vga_hsync;
  //vga clk to whatever
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_vsync;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]    r_vga_hsync;
  (* ASYNC_REG = "TRUE" *) reg   [14:0]    r_vga_addr_sync[1:0];
  
  //DMA reg
  reg   [ 5:0]    r_page;
  reg   [13:0]    r_addr_start;
  reg   [14:0]    r_words_used;
  
  //wire connections
  //vga
  wire            w_vga_vsync;
  wire            w_vga_hsync;
  wire            w_vga_vblank;
  wire            w_vga_hblank;
  wire            w_vga_data_read_active;
  //vga data
  wire  [17:0]    w_vga_addr;
  wire  [31:0]    w_vga_data;
  wire            w_vga_addr_valid;
  wire  [ 7:0]    w_vga_palette_addr;
  wire  [23:0]    w_vga_palette_data;
  wire            w_vga_palette_addr_valid;

  //dma signals, these are fixed for some.
  assign s_axi_dma_vga_araddr  = r_vga_araddr;
  assign s_axi_dma_vga_arcache = 4'b0011; //per vivado
  assign s_axi_dma_vga_arlen   = 8'hFF;   //1024 bytes (256 beats) per transfer
  assign s_axi_dma_vga_arprot  = 3'h0;    //per vivado
  assign s_axi_dma_vga_arsize  = 3'h2;    //4 bytes per transfer
  assign s_axi_dma_vga_arid    = 2'h0;    //No ID needed, default to 0
  assign s_axi_dma_vga_arvalid = r_vga_arvalid;
  assign s_axi_dma_vga_arburst = 2'h1;    // increment burst type (0, 4, 8...)
  assign s_axi_dma_vga_rready  = r_vga_rready;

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
      r_control_reg   <= 5'd0;

    end else begin
      r_up_rack   <= 1'b0;
      r_up_wack   <= 1'b0;
      r_up_rdata  <= r_up_rdata;

      r_up_rack <= up_rreq;

      r_palette_valid <= 1'b0;

      //register and cross clock domains for control signals.
      r_status_reg_sync[1] <= {w_vga_data_read_active, w_vga_hblank, w_vga_vblank, w_vga_vsync};
      r_status_reg_sync[0] <= r_status_reg_sync[1];

      if(up_rreq == 1'b1)
      begin

        case(up_raddr[3:0])
          BASE_ADDRESS: begin
            r_up_rdata[31:20] <= {r_base_address, {20{1'b0}}};
          end
          PALETTE_DATA: begin
            r_up_rdata <= r_palette_data;
          end
          STATUS_REG: begin
            r_up_rdata <= {{28{1'b0}}, r_status_reg_sync[0]};
          end
          CONTROL_REG: begin
            r_up_rdata <= {{27{1'b0}}, r_control_reg};;
          end
          default:begin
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
            r_control_reg <= up_wdata[4:0];
          end
          default:begin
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

      r_vga_vsync[0]  <= 1'b0;
      r_vga_vsync[1]  <= 1'b0;
      rr_vga_vsync    <= 1'b0;
      
      r_vga_hsync[0]  <= 1'b0;
      r_vga_hsync[1]  <= 1'b0;
      rr_vga_hsync    <= 1'b0;
    end else begin
      //sync between clock domains from vga clk to axi clk
      r_vga_vsync[1] <= w_vga_vsync;
      r_vga_vsync[0] <= r_vga_vsync[1];
      r_vga_hsync[1] <= w_vga_hsync;
      r_vga_hsync[0] <= r_vga_hsync[1];

      rr_vga_hsync <= r_vga_hsync[0];

      rr_vga_vsync <= r_vga_vsync[0];

      r_irq <= (r_vga_vsync[0] != rr_vga_vsync ? r_vga_vsync[0] & r_control_reg[IRQ_ENABLE_VSYNC] : 1'b0)
             | (r_vga_hsync[0] != rr_vga_hsync ? r_vga_hsync[0] & r_control_reg[IRQ_ENABLE_HSYNC] : 1'b0);

    end
  end

  //axi dma input
  always @(posedge s_axi_dma_vga_aclk)
  begin
    if(s_axi_dma_vga_arstn == 1'b0)
    begin
      r_base_address_sync[0]  <= 12'd0;
      r_base_address_sync[1]  <= 12'd0;
      r_control_reg_sync[0]   <= 5'd0;
      r_control_reg_sync[1]   <= 5'd0;
      
      r_state           <= IDLE;
      r_page            <= 6'd0;
      r_addr_start      <= 14'd0;
      r_words_used      <= 15'd0;
      r_vga_araddr      <= 32'd0;
      r_vga_arvalid     <= 1'b0;
      r_vga_rready      <= 1'b0;
      r_vga_addr        <= 14'd0;
      r_vga_data        <= 32'd0;
      r_vga_addr_valid  <= 1'b0;
      
      r_vga_addr_sync[0]  <= 15'd0;
      r_vga_addr_sync[1]  <= 15'd0;
    end else begin
      r_state <= r_state;

      r_vga_araddr  <= r_vga_araddr;
      r_vga_arvalid <= r_vga_arvalid;
      r_vga_rready  <= r_vga_rready;
      r_vga_addr    <= r_vga_addr;
      
      r_base_address_sync[1] <= r_base_address;
      r_base_address_sync[0] <= r_base_address_sync[1];
      
      r_control_reg_sync[1] <= r_control_reg;
      r_control_reg_sync[0] <= r_control_reg_sync[1];
      
      r_vga_addr_sync[1]  <= {1'b0, w_vga_addr[13:0]};
      r_vga_addr_sync[0]  <= r_vga_addr_sync[1];

      r_vga_data        <= 32'd0;
      r_vga_addr_valid  <= 1'b0;
      
      r_page <= r_page;
      r_addr_start <= r_addr_start;

      //calculate the current position using binary unsigned overflow method.
      r_words_used <= ((r_vga_addr_sync[0] - {1'b0, r_addr_start}) & ROLLOVER_MASK);
      
      if(r_control_reg_sync[0][BLANK_OUTPUT_ENABLE])
      begin
        r_addr_start  <= 14'd0;
        r_page        <= 6'd0;
        r_state       <= IDLE;
      end else begin
        case(r_state)
          IDLE:
          begin
            // will be some clock cycles behind, not a big deal since the DMA clock domain
            // should be the faster domain.
            if(r_words_used >= 15'd8192)
            begin
              r_vga_araddr  <= {r_base_address_sync[0], r_page, r_addr_start};
              r_vga_arvalid <= 1'b1;
              r_vga_rready  <= 1'b0;

              r_addr_start  <= r_addr_start + 14'd1024;
              
              r_state <= ADDR_WAIT;
            end
          end
          ADDR_WAIT:
          begin
            if(s_axi_dma_vga_arready)
            begin
              r_vga_araddr  <= 32'd0;
              r_vga_arvalid <= 1'b0;
              r_vga_rready  <= 1'b1;
              
              r_state <= TRANSFER;
            end
          end
          TRANSFER:
          begin
            r_vga_rready      <= 1'b1;
            r_vga_addr        <= 14'd0;
            r_vga_data        <= 32'd0;
            r_vga_addr_valid  <= 1'b0;

            if(s_axi_dma_vga_rlast)
            begin
              r_state       <= IDLE;
              r_vga_rready  <= 1'b0;
              
              //based on mode, change the r_addr_start and r_page to 0 if we are complete.
              case(r_control_reg_sync[0][MODE_320P:MODE_8BIT])
                MODE_VGA_640_16BIT_RGB:
                begin
                  if(r_addr_start == 14'd0)
                  begin
                    r_page <= r_page + 6'd1;
                    
                    if(r_page >= 6'd9)
                    begin
                      r_page <= 6'd0;
                    end
                  end
                end
                MODE_VGA_320_16BIT_RGB:
                begin
                  if(r_addr_start == 14'd0)
                  begin
                    r_page <= r_page + 6'd1;
                    
                    if(r_page >= 6'd1)
                    begin
                      r_page <= 6'd0;
                    end
                  end
                end
                MODE_VGA_640_8BIT_PRGB:
                begin
                  if(r_addr_start == 14'd0)
                  begin
                    r_page <= r_page + 6'd1;
                    
                    if(r_page >= 6'd4)
                    begin
                      r_page <= 6'd0;
                    end
                  end
                end
                MODE_VGA_320_8BIT_PRGB:
                begin
                  r_page <= 6'd0;
                end
              endcase
            end

            //if its valid, and the id is 0, test this by or'ing all bits in
            //id and inverting. only zero will be 0 flipped to 1.
            if(s_axi_dma_vga_rvalid && ~(|s_axi_dma_vga_rid))
            begin
              r_vga_addr        <= r_vga_addr + 14'd1;
              r_vga_data        <= s_axi_dma_vga_rdata;
              r_vga_addr_valid  <= 1'b1;
            end
            
          end
          default:
          begin
            r_state       <= IDLE;
            r_vga_rready  <= 1'b0;
          end
        endcase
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
    .wr_clk(s_axi_dma_vga_aclk),
    .wr_rstn(s_axi_dma_vga_arstn),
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
    .data_read_active(w_vga_data_read_active)
  );
endmodule
