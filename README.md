# BUS SIMPLE VGA
### Generate VGA output from RAM in framebuffer (AXI_LITE)
---

![image](docs/manual/img/AFRL.png)

---

  author: Jay Convertino   
  
  date: 2024.07.25
  
  details: Interface VGA monitors by generating 640x480@60 or 320x200(640x400)@70. Read from RAM using DMA
  
  license: MIT   
   
  Actions:  

  [![Lint Status](../../actions/workflows/lint.yml/badge.svg)](../../actions)  
  [![Manual Status](../../actions/workflows/manual.yml/badge.svg)](../../actions)  
  
---

### Version
#### Current
  - V1.0.0 - initial release

#### Previous
  - none

### DOCUMENTATION
  For detailed usage information, please navigate to one of the following sources. They are the same, just in a different format.

  - [bus_simple_vga.pdf](docs/manual/bus_simple_vga.pdf)
  - [github page](https://johnathan-convertino-afrl.github.io/bus_simple_vga/)

### PARAMETERS

 *   DEFAULT_BASE_ADDR   - base offset for DMA reads (top 12 bits, 1MB aligned)

### REGISTERS

  - 0x00 = BASE_ADDRESS (R/W)
    * BASE_ADDRESS register, only the top 12 bits can be set. Defaults to DEFAULT_BASE_ADDR.
  - 0x04 = PALETTE_DATA (R/W)
    * PALETTE_DATA register, top 8 bits are the palette address. The bottom 24 are the RGB 24 bit color converted
      to 6 bit for each colors (slice, take top 6 bits). Read will be the last value written.
  - 0x08 = STATUS_REG (R)
    * DMA READ ACTIVE              - 4, A DMA request has been made and we are reading data from the RAM.
    * VGA BUFFER READ ACTIVE       - 3, VGA core is reading from the block RAM page buffer.
    * HORIZONAL BLANK ACTIVE       - 2, Current VGA output is blank in the horizontal field.
    * VERITCAL BLANK ACTIVE        - 1, Current VGA output is blank in the vertical field.
    * VERTICAL SYNC ACTIVE         - 0, Current VGA output is vertical sync active.
  - 0x0C = CONTROL_REG (R/W)
    * IRQ_ENABLE_VSYNC             - 0,  Control register offset bit to use vsync as a interrupt.
    * IRQ_ENABLE_HSYNC             - 1,  Control register offset bit to use hsync as a interrupt.
    * IRQ_ENABLE_VBLANK            - 2,  Control register offset bit to use vblank as a interrupt.
    * MODE_8BIT                    - 3,  Control register offset bit 8 bit color palette mode
    * MODE_320P                    - 4,  Control register offset bit 320P image mode (640x400@70hz)
    * BLANK_OUTPUT_ENABLE          - 5,  Control register offset bit Disable output and display only a black image.

### COMPONENTS
#### SRC

* up_bus_simple_vga.v
* simple_vga.v
* axi_lite_simple_vga.v
  
#### TB

* tb_cocotb_up.v
* tb_cocotb_up.py
* tb_cocotb_axi_lite.v
* tb_cocotb_axi_lite.py
* tb_cocotb_vga.v
* tb_cocotb_vga.py

### FUSESOC

* fusesoc_info.core created.
* Simulation uses cocotb with icarus to run data through the core.

#### Targets

* RUN WITH: (fusesoc run --target=sim VENDER:CORE:NAME:VERSION)
  - default (for IP integration builds)
  - lint
  - sim_cocotb

