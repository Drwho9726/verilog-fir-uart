`timescale 1ns/1ps

// UART transmitter: 1 start bit, DATA_BITS data bits (LSB first), 1 stop bit.
//
// CLKS_PER_BIT = clk_frequency / baud_rate.  The transmitter is busy while a
// frame is being sent; `valid` is ignored unless the transmitter is idle.
//
// Synthesizable Verilog-2001/2005.  No hardware measurement is implied.

`default_nettype none

module uart_tx #(
    parameter integer CLKS_PER_BIT = 434,  // e.g. 50 MHz / 115200
    parameter integer DATA_BITS    = 8
) (
    input  wire                  clk,
    input  wire                  rst,
    input  wire [DATA_BITS-1:0]  data,
    input  wire                  valid,
    output reg                   tx,
    output reg                   busy
);

    localparam [1:0] IDLE  = 2'd0;
    localparam [1:0] START = 2'd1;
    localparam [1:0] DATA  = 2'd2;
    localparam [1:0] STOP  = 2'd3;

    // verilator lint_off WIDTHTRUNC
    localparam [15:0] CPB_MINUS_1 = CLKS_PER_BIT - 1;
    localparam [$clog2(DATA_BITS)-1:0] LAST_BIT = DATA_BITS - 1;
    // verilator lint_on WIDTHTRUNC

    reg [1:0]  state;
    reg [15:0] clk_count;
    reg [$clog2(DATA_BITS)-1:0] bit_index;
    reg [DATA_BITS-1:0] data_reg;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state      <= IDLE;
            clk_count  <= 16'd0;
            bit_index  <= {($clog2(DATA_BITS)){1'b0}};
            data_reg   <= {DATA_BITS{1'b0}};
            tx         <= 1'b1;
            busy       <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    tx        <= 1'b1;
                    busy      <= 1'b0;
                    clk_count <= 16'd0;
                    if (valid) begin
                        data_reg  <= data;
                        busy      <= 1'b1;
                        state     <= START;
                    end
                end

                START: begin
                    tx <= 1'b0;
                    if (clk_count == CPB_MINUS_1) begin
                        clk_count <= 16'd0;
                        bit_index <= {($clog2(DATA_BITS)){1'b0}};
                        state     <= DATA;
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end

                DATA: begin
                    tx <= data_reg[bit_index];
                    if (clk_count == CPB_MINUS_1) begin
                        clk_count <= 16'd0;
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
                    tx <= 1'b1;
                    if (clk_count == CPB_MINUS_1) begin
                        clk_count <= 16'd0;
                        busy      <= 1'b0;
                        state     <= IDLE;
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
