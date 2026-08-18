/*
 * Copyright (c) 2024 Your Name
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_LnL_SoC (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  reg rst_n_i;
  always @(posedge clk or negedge rst_n)
    if (~rst_n) rst_n_i <= 1'b0;
    else rst_n_i <= 1'b1;

  supply0 minus;
  supply1 plus;
  wire [15:0] data_to_dev, data_to_cpu, boot_to_cpu;
  wire [11:0] addr_to_memio;
  wire [7:0] spi_to_cpu, uart_to_cpu, zeronet;
  wire rw_to_mem, load_spi, unload_spi, en_to_spi, en_to_dev, en_to_boot, en_to_timer, en_to_pwm, en_to_uart, baudclk, rxnet;

  // All output pins must be assigned. If not used, assign to 0.
  assign uio_out[3] = 0;
  // All output enable signals must be driven properly.
  assign uio_oe[7:3] = 5'b11110; // Lower nibble all input, Upper all output
  assign uio_oe[2] = 1; //uio_out[2] is ssn_out from SPI
  assign uio_oe[1] = 0; //uio_in[1] is miso in to SPI
  assign uio_oe[0] = uio_out[0] ? 1 : 0; // IN/OUT indicator of CPU

  assign zeronet = 8'h00; // to put 0s on the upper 8 bits of data bus
  assign en_to_uart = |addr_to_memio[11:8] & en_to_dev;
  assign en_to_spi = ~(|addr_to_memio[11:8]) & addr_to_memio[7] & en_to_dev;
  assign en_to_pwm = ~(|addr_to_memio[11:7]) & addr_to_memio[6] & en_to_dev;
  assign en_to_timer = ~(|addr_to_memio[11:6]) & addr_to_memio[5] & en_to_dev;
  assign en_to_boot = ~(|addr_to_memio[11:5]) & en_to_dev;
  assign load_spi = rw_to_mem & en_to_spi;
  assign unload_spi = ~rw_to_mem & en_to_spi;
  assign data_to_cpu[7:0] = en_to_spi ? spi_to_cpu : en_to_uart ? uart_to_cpu : boot_to_cpu[7:0];
  assign data_to_cpu[15:8] = (en_to_spi || en_to_uart) ? zeronet : boot_to_cpu[15:8];

  cpu cpu0 (
`ifdef USE_POWER_PINS
    .vccd1(plus),
    .vssd1(minus),
`endif
    .clkin(clk),
    .rst(~rst_n_i),
    .addr(addr_to_memio),
    .datain(data_to_cpu),
    .dataout(data_to_dev),
    .keyboard(ui_in),
    .display(uo_out),
    .en_inp(uio_in[0]),
    .en_out(uio_out[0]),
    .rdwr(rw_to_mem),
    .en(en_to_dev)
  );
  bootrom mem0 (
`ifdef USE_POWER_PINS
    .vccd1(plus),
    .vssd1(minus),
`endif
    .clk(clk),
    .rst(~rst_n_i),
    .addr(addr_to_memio[4:0]),
    .dout(boot_to_cpu),
    .cs(en_to_boot),
    .we(rw_to_mem)
  );
  spi spi0 (
`ifdef USE_POWER_PINS
    .vccd1(plus),
    .vssd1(minus),
`endif
    .reset(~rst_n_i),
    .clock_in(clk),
    .load(load_spi),
    .unload(unload_spi),
    .datain(data_to_dev[7:0]),
    .dataout(spi_to_cpu),
    .sclk(uio_out[6]),
    .miso(uio_in[1]),
    .mosi(uio_out[5]),
    .ssn_in(uio_in[2]),
    .ssn_out(uio_out[2])
  );
  timer T0 (
`ifdef USE_POWER_PINS
    .vccd1(plus),
    .vssd1(minus),
`endif
    .rst(~rst_n_i),
    .clkin(clk),
    .cs(en_to_timer),
    .divby(data_to_dev[2:0]),
    .clkout(baudclk)
  );
  pwm P0 (
`ifdef USE_POWER_PINS
    .vccd1(plus),
    .vssd1(minus),
`endif
    .reset(~rst_n_i),
    .clkin(clk),
    .cs(en_to_pwm),
    .uptime(data_to_dev[2:0]),
    .clkout(uio_out[4])
  );
  uart U0 (
    .clk(baudclk),
    .reset(~rst_n_i),
    .tx_start(en_to_uart),
    .tx_data(data_to_dev[7:0]),
    .tx_done(uio_out[1]),
    .serial_tx(uio_out[7]),
    .serial_rx(uio_in[3]),
    .rx_data(uart_to_cpu),
    .rx_valid(rxnet)
);

  // List all unused inputs to prevent warnings
  wire _unused_pins = ena;
  wire [3:0] _unused_pin = uio_in[7:4];
  wire [7:0] _unused_pins_dat = data_to_dev[15:8];

endmodule
