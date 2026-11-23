//******************************************************************************
// file:    simple_vga.v
//
// author:  JAY CONVERTINO
//
// date:    2026/10/19
//
// about:   Brief
// Simple core with ram read interface to VGA data. Always read 4 bytes, but can
// be set to a 8 bit mode or 16 bit color mode. 16 bit is the default for
// Linux Framebuffer compatibility. Supports 320x200 scaled to 640x400 at 70Hz refresh.
//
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
 * Module: simple_vga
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
 *   enabled            - Active high to enable rd_data for pixesl, other wise 000 (black) will be output from vga r,g,b.
 *   vblank             - Active high to indicate Vertical front, back porch, and sync (display of actual pixel data and requests inactive.)
 *   hblank             - Active high to indicate Horizontal front, back porch, and sync.
 *   data_read_active   - Active high to indicate palette or read for data is active from its associated buffer.
 *   line_read          - Active high to indicate the line is being read and it is the last time it will be read for 320p
 */
module simple_vga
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
  //VGA counter numbers for 25 Mhz input clock.
  //These are in clock ticks.
  //Horizontal
  localparam H_SYNC         = 96;
  localparam H_BACK_PORCH   = 48;
  localparam H_FRONT_PORCH  = 16;
  localparam H_PIXELS_640   = 640;
  localparam H_PIXELS_320   = 320;
  localparam H_CLOCK_CYCLES = H_SYNC + H_BACK_PORCH + H_FRONT_PORCH + H_PIXELS_640;
  //These are in horizontal lines
  localparam V_SYNC             = 2;
  localparam V_BACK_PORCH       = 33;
  localparam V_BACK_PORCH_320   = 35;
  localparam V_FRONT_PORCH      = 10;
  localparam V_FRONT_PORCH_320  = 12;
  localparam V_PIXELS_640       = 480;
  localparam V_PIXELS_320       = 200;
  localparam V_CLOCK_CYCLES     = V_PIXELS_640 + V_SYNC + V_BACK_PORCH + V_FRONT_PORCH;
  localparam V_CLOCK_CYCLES_320 = V_PIXELS_320*2 + V_SYNC + V_BACK_PORCH_320 + V_FRONT_PORCH_320;

  //modes
  // 0th bit is 8bit mode active, 1s bit is 320 mode active. (both active is 13H).
  localparam MODE_VGA_640_16BIT_RGB = 2'b00; // 60Hz
  localparam MODE_VGA_320_16BIT_RGB = 2'b10; // 70Hz
  localparam MODE_VGA_640_8BIT_PRGB = 2'b01; // 60Hz
  localparam MODE_VGA_320_8BIT_PRGB = 2'b11; // 13h, 70Hz

  //pixel read registers
  //ir is input register, meaning its associated with a input signal
  reg           ir_rd_data_valid; //timed to show rd_data is valid.
  reg   [17:0]  r_rd_addr;
  reg           r_rd_addr_valid;
  reg           r_rd_data_valid;
  reg   [31:0]  r_rd_data;

  //palette address registers
  reg   [ 7:0]  r_palette_addr;
  reg           r_palette_addr_valid;
  reg           r_palette_data_valid;

  //vga output registers
  reg   [ 5:0]  r_vga_r;
  reg   [ 5:0]  r_vga_g;
  reg   [ 5:0]  r_vga_b;
  reg           r_vga_hsync;
  reg           r_vga_vsync;
  reg           r_vblank;
  reg           r_hblank;

  //counters
  reg   [ 7:0]  r_rstn;
  reg   [ 9:0]  r_hscan;
  reg   [ 9:0]  r_vscan;
  reg   [ 2:0]  r_data_byte_counter;
  reg   [ 2:0]  r_palette_byte_counter;
  reg   [ 2:0]  r_addr_byte_counter;
  
  integer index = 0;

  // clock domain crossing if control signals come from a different clock domain.
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]  r_mode_8bit;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]  r_mode_320p;
  (* ASYNC_REG = "TRUE" *) reg   [ 1:0]  r_enabled;

  //output signals assigned from registers.
  assign rd_addr            = r_rd_addr;
  assign rd_addr_valid      = r_rd_addr_valid;
  assign palette_addr       = r_palette_addr;
  assign palette_addr_valid = r_palette_addr_valid;
  assign vga_r              = r_vga_r;
  assign vga_g              = r_vga_g;
  assign vga_b              = r_vga_b;
  assign vga_hsync          = r_vga_hsync;
  assign vga_vsync          = r_vga_vsync;
  assign vblank             = r_vblank;
  assign hblank             = r_hblank;
  assign data_read_active   = r_palette_addr_valid | r_rd_addr_valid | ir_rd_data_valid | r_palette_data_valid;
  assign line_read          = ~r_vscan[0] | ~r_mode_320p[0];

  //clock domain crossing for control signals
  always @(posedge clk)
  begin
    if(rstn == 1'b0)
    begin
      r_mode_8bit <= 2'b00;
      r_mode_320p <= 2'b00;
      r_enabled   <= 2'b00;
    end else begin
      r_mode_8bit[0] <= r_mode_8bit[0];
      r_mode_8bit[1] <= r_mode_8bit[1];

      r_mode_320p[0] <= r_mode_320p[0];
      r_mode_320p[1] <= r_mode_320p[1];

      r_enabled[0]   <= r_enabled[0];
      r_enabled[1]   <= r_enabled[1];

      //only update in inactive region
      if(r_vblank)
      begin
        r_mode_8bit[1] <= mode_8bit;
        r_mode_8bit[0] <= r_mode_8bit[1];

        r_mode_320p[1] <= mode_320p;
        r_mode_320p[0] <= r_mode_320p[1];

        r_enabled[1]   <= enabled;
        r_enabled[0]   <= r_enabled[1];
      end
    end
  end

  //inactive region
  always @(posedge clk)
  begin
    if(rstn == 1'b0)
    begin
      r_vblank <= 1'b0;
      r_hblank <= 1'b0;
    end else begin
      r_vblank <= 1'b0;
      r_hblank <= 1'b0;

      //only in inactive region
      if(r_vscan < (r_mode_320p[0] ? V_BACK_PORCH_320 + V_FRONT_PORCH_320 : V_BACK_PORCH + V_FRONT_PORCH) + V_SYNC)
      begin
        r_vblank <= 1'b1;
      end
      
      if(r_hscan < (H_BACK_PORCH + H_SYNC - 1))
      begin
        r_hblank <= 1'b1;
      end

      if(r_hscan >= (H_CLOCK_CYCLES - H_FRONT_PORCH - 1))
      begin
        r_hblank <= 1'b1;
      end
    end
  end
  
  //hold reset
  always @(posedge clk)
  begin
    if(rstn == 1'b0)
    begin
      r_rstn <= 8'h00;
    end else begin
      r_rstn <= {r_rstn[6:0], 1'b1};
    end
  end

  //free running counter and sync gen
  always @(posedge clk)
  begin
    if((rstn == 1'b0) || (&r_rstn == 1'b0))
    begin
      //counters
      r_hscan <= 10'd0;
      r_vscan <= 10'd0;
      r_vga_hsync <= ~r_rstn[6];
      r_vga_vsync <= (~r_rstn[6] ? 1'b1 : ~r_mode_320p[0]);
    end else begin
      r_hscan <= r_hscan + 10'd1;
      r_vga_hsync <= r_vga_hsync;
      r_vga_vsync <= r_vga_vsync;
      
      if(r_hscan >= H_SYNC - 1)
      begin
        r_vga_hsync <= 1'b1;
      end
      
      if(r_hscan >= H_CLOCK_CYCLES - 1)
      begin
        r_hscan <= 10'd0;
        r_vscan <= r_vscan + 10'd1;
        
        r_vga_hsync <= 1'b0;
        r_vga_vsync <= ~r_mode_320p[0];
        
        if(r_mode_320p[0])
        begin
          if((r_vscan >= V_FRONT_PORCH_320 - 1) && (r_vscan < V_FRONT_PORCH_320 + V_SYNC - 1))
          begin
            r_vga_vsync <= 1'b1;
          end
        end else begin
          if((r_vscan >= V_FRONT_PORCH - 1) && (r_vscan < V_FRONT_PORCH + V_SYNC - 1))
          begin
            r_vga_vsync <= 1'b0;
          end
        end
        
        // offset by one, and in the case of 320 mode, its 446 not 521
        if((r_vscan >= (r_mode_320p[0] ? V_CLOCK_CYCLES_320 : V_CLOCK_CYCLES)-1))
        begin
          r_vscan <= 10'd0;
        end
      end
    end
  end

  //pixel data read.
  always @(posedge clk)
  begin
    if(rstn == 1'b0)
    begin
      r_rd_addr               <= 18'd0;
      r_rd_addr_valid         <= 1'b0;
      r_rd_data               <= 32'd0;
      r_data_byte_counter     <= 3'd0;
      r_palette_byte_counter  <= 3'd0;
      r_addr_byte_counter     <= 3'd0;
      r_palette_addr          <= 8'd0;
      r_palette_addr_valid    <= 1'b0;
      r_palette_data_valid    <= 1'b0;
      r_rd_data_valid         <= 1'b0;
      ir_rd_data_valid        <= 1'b0;
    end else begin
      r_rd_addr       <= r_rd_addr;
      
      r_data_byte_counter   <= 3'd0;

      r_rd_addr_valid <= 1'b0;
      r_rd_data       <= 32'd0;

      r_palette_addr_valid <= 1'b0;
      r_palette_addr       <= 8'd0;
      
      //indicate data is valid one clock cycle behind the address (BRAM access).
      ir_rd_data_valid      <= r_rd_addr_valid;
      r_rd_data_valid       <= ir_rd_data_valid;
      r_palette_data_valid  <= r_palette_addr_valid;
      
      //when read address is valid start incrementing based on the pixel size and bit depth.
      if(r_rd_addr_valid)
      begin
        r_addr_byte_counter <= r_addr_byte_counter + 1;
        
        case({r_mode_320p[0], r_mode_8bit[0]})
          MODE_VGA_640_16BIT_RGB: //16bit color, 640 pixels
          begin
            r_rd_addr <= r_rd_addr + r_addr_byte_counter[0];
          end
          MODE_VGA_320_16BIT_RGB: //16bit color, 320 pixels (strech to 640)
          begin
            r_rd_addr <= (r_addr_byte_counter[1:0] == 3 ?  r_rd_addr + 1 : r_rd_addr);
          end
          MODE_VGA_640_8BIT_PRGB: //8bit color, 640 pixels
          begin
            r_rd_addr <= (r_addr_byte_counter[1:0] == 3 ? r_rd_addr + 1 : r_rd_addr);
          end
          MODE_VGA_320_8BIT_PRGB: //8bit color, 320 pixels
          begin
            r_rd_addr <= (r_addr_byte_counter == 7 ? r_rd_addr + 1 : r_rd_addr);
          end
        endcase
      end

      //if the read data is valid, read data for 16bit RGB mode, or read as a palette address for 8bit mode.
      if(ir_rd_data_valid)
      begin
      
        r_palette_byte_counter <= r_palette_byte_counter + 1;
        
        r_data_byte_counter <= r_data_byte_counter + 1;

        case({r_mode_320p[0], r_mode_8bit[0]})
          MODE_VGA_640_16BIT_RGB: //16bit color, 640 pixels
          begin
            r_rd_data <= (r_data_byte_counter[0] ? {16'h0000, rd_data[31:16]} : rd_data);
          end
          MODE_VGA_320_16BIT_RGB: //16bit color, 320 pixels (strech to 640)
          begin
            r_rd_data <= (r_data_byte_counter[1:0] < 2 ? rd_data : {16'h0000, rd_data[31:16]});
          end
          MODE_VGA_640_8BIT_PRGB: //8bit color, 640 pixels
          begin
            r_palette_addr  <= rd_data[8*r_palette_byte_counter[1:0] +: 8];
            r_palette_addr_valid <= 1'b1;
          end
          MODE_VGA_320_8BIT_PRGB: //8bit color, 320 pixels
          begin
            r_palette_addr  <= rd_data[8*r_palette_byte_counter[2:1] +: 8];
            r_palette_addr_valid <= 1'b1;
          end
        endcase
      end

      //the read address is valid the needed number of clock cycles. For palette mode we have two more due to the palette look up.
      if((r_hscan >= H_BACK_PORCH + H_SYNC - 4 - r_mode_8bit[0]) && (r_hscan < H_CLOCK_CYCLES - H_FRONT_PORCH - 4 - r_mode_8bit[0]))
      begin
        r_rd_addr_valid <= 1'b1;
      end

      //in 320 mode the horizontal lines are doubled, and the value is different for 8bit vs 16bit mode. 16bit mode reads more bytes for the same number of pixels.
      if((r_hscan == H_CLOCK_CYCLES-1) && r_mode_320p[0])
      begin
        r_rd_addr <= (r_vscan[0] ? r_rd_addr - (80 << ~r_mode_8bit[0]) : r_rd_addr);
      end

      //once we are no longer displaying any visible lines, reset the counters.
      if((r_vscan < (r_mode_320p[0] ? V_BACK_PORCH_320 + V_FRONT_PORCH_320 : V_BACK_PORCH + V_FRONT_PORCH) + V_SYNC))
      begin
        r_rd_addr           <= 18'd0;
        r_rd_addr_valid     <= 1'b0;
        r_data_byte_counter <= 3'd0;
      end
    end
  end

  //pixel data render
  always @(posedge clk)
  begin
    if(rstn == 1'b0)
    begin
      r_vga_r <= 6'd0;
      r_vga_g <= 6'd0;
      r_vga_b <= 6'd0;
    end else begin
      r_vga_r <= 6'd0;
      r_vga_g <= 6'd0;
      r_vga_b <= 6'd0;
      
      //8 bit mode should be a RAM table lookup that is a updatable palette from doom.
      if((r_mode_8bit[0] ? r_palette_data_valid : r_rd_data_valid) && r_enabled[0])
      begin
        r_vga_r <= (r_mode_8bit[0] ? palette_data[23:18] : {r_rd_data[15:11], 1'b0});
        r_vga_g <= (r_mode_8bit[0] ? palette_data[15:10] :  r_rd_data[10:5]);
        r_vga_b <= (r_mode_8bit[0] ? palette_data[ 7: 2] : {r_rd_data[ 4: 0], 1'b0});
      end
    end
  end

endmodule
