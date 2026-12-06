`timescale 1ns/1ps

// UART receiver: 1 start bit, DATA_BITS data bits (LSB first), 1 stop bit.
//
// The input is double-registered before use.  The receiver samples the start
// bit at its centre, then each data bit at its centre, then the stop bit.
// `valid` pulses for one clock when a frame with a high stop bit is received;
// a low stop bit sets `frame_error` and does not pulse `valid`.
//
// CLKS_PER_BIT = clk_frequency / baud_rate, and must be >= 4.
//
// Synthesizable Verilog-2001/2005.  No hardware measurement is implied.

`default_nettype none

module uart_rx #(
    parameter integer CLKS_PER_BIT = 434,
    parameter integer DATA_BITS    = 8
) (
    input  wire                  clk,
    input  wire                  rst,
    input  wire                  rx,
    output reg  [DATA_BITS-1:0]  data_out,
    output reg                   valid,
    output reg                   frame_error
);

    localparam [1:0] IDLE  = 2'd0;
    localparam [1:0] START = 2'd1;
    localparam [1:0] DATA  = 2'd2;
    localparam [1:0] STOP  = 2'd3;

    localparam integer HALF_BIT = CLKS_PER_BIT / 2;
    // verilator lint_off WIDTHTRUNC
    localparam [15:0] CPB_MINUS_1 = CLKS_PER_BIT - 1;
    localparam [15:0] HALF_MINUS_1 = HALF_BIT - 1;
    localparam [$clog2(DATA_BITS)-1:0] LAST_BIT = DATA_BITS - 1;
    // verilator lint_on WIDTHTRUNC

    reg [1:0]  state;
    reg [15:0] clk_count;
    reg [$clog2(DATA_BITS)-1:0] bit_index;
    reg [DATA_BITS-1:0] data_reg;
    reg rx_meta;
    reg rx_sync;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
        end else begin
            rx_meta <= rx;
            rx_sync <= rx_meta;
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state       <= IDLE;
            clk_count   <= 16'd0;
            bit_index   <= {($clog2(DATA_BITS)){1'b0}};
            data_reg    <= {DATA_BITS{1'b0}};
            data_out    <= {DATA_BITS{1'b0}};
            valid       <= 1'b0;
            frame_error <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    valid       <= 1'b0;
                    frame_error <= 1'b0;
                    clk_count   <= 16'd0;
                    if (!rx_sync) begin
                        state <= START;
                    end
                end

                START: begin
                    if (clk_count == HALF_MINUS_1) begin
                        clk_count <= 16'd0;
                        if (!rx_sync) begin
                            bit_index <= {($clog2(DATA_BITS)){1'b0}};
                            state     <= DATA;
                        end else begin
                            state <= IDLE;  // false start
                        end
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end

                DATA: begin
                    if (clk_count == CPB_MINUS_1) begin
                        clk_count <= 16'd0;
                        data_reg[bit_index] <= rx_sync;
                        if (bit_index == LAST_BIT) begin
                            state <= STOP;
                        end else begin
                            bit_index <= bit_index + 1'b1;
                        end
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end

                STOP: begin
                    if (clk_count == CPB_MINUS_1) begin
                        clk_count   <= 16'd0;
                        data_out    <= data_reg;
                        valid       <= rx_sync;
                        frame_error <= ~rx_sync;
                        state       <= IDLE;
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end

endmodule

`default_nettype wire
