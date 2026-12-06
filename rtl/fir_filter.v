`timescale 1ns/1ps

// 16-tap symmetric fixed-point FIR filter.
//
// Coefficients are Q1.14 and symmetric: c0..c7, c7..c0.  The implementation
// pre-adds the symmetric sample pairs, so it uses 8 multipliers instead of 16.
// The accumulator is shifted right by FRAC_BITS and saturated to OUT_WIDTH.
//
// Latency: one clock from sample_valid to sample_out_valid.
//
// This is synthesizable Verilog-2001/2005.  It is a circuit-level design; no
// hardware measurement is implied.

`default_nettype none

module fir_filter #(
    parameter integer DATA_WIDTH = 16,
    parameter integer COEF_WIDTH = 16,
    parameter integer OUT_WIDTH  = 16,
    parameter integer FRAC_BITS  = 14,
    parameter signed [COEF_WIDTH-1:0] C0 = -16'sd57,
    parameter signed [COEF_WIDTH-1:0] C1 = -16'sd79,
    parameter signed [COEF_WIDTH-1:0] C2 = -16'sd70,
    parameter signed [COEF_WIDTH-1:0] C3 =  16'sd146,
    parameter signed [COEF_WIDTH-1:0] C4 =  16'sd725,
    parameter signed [COEF_WIDTH-1:0] C5 =  16'sd1642,
    parameter signed [COEF_WIDTH-1:0] C6 =  16'sd2623,
    parameter signed [COEF_WIDTH-1:0] C7 =  16'sd3262
) (
    input  wire                         clk,
    input  wire                         rst,
    input  wire signed [DATA_WIDTH-1:0] sample_in,
    input  wire                         sample_valid,
    output reg  signed [OUT_WIDTH-1:0]  sample_out,
    output reg                          sample_out_valid
);

    localparam integer TAPS      = 16;
    localparam integer HALF_TAPS = TAPS / 2;
    localparam integer PROD_WIDTH = DATA_WIDTH + 1 + COEF_WIDTH;
    localparam integer ACC_WIDTH  = PROD_WIDTH + 3;  // log2(8) = 3

    localparam signed [ACC_WIDTH-1:0] MAX_OUT_EXT = (1 <<< (OUT_WIDTH-1)) - 1;
    localparam signed [ACC_WIDTH-1:0] MIN_OUT_EXT = -(1 <<< (OUT_WIDTH-1));
    localparam        [OUT_WIDTH-1:0] MAX_OUT = {1'b0, {(OUT_WIDTH-1){1'b1}}};
    localparam        [OUT_WIDTH-1:0] MIN_OUT = {1'b1, {(OUT_WIDTH-1){1'b0}}};

    reg signed [DATA_WIDTH-1:0] history [0:TAPS-1];
    reg                         sample_valid_d;
    wire signed [DATA_WIDTH:0]  pair_sum [0:HALF_TAPS-1];
    wire signed [PROD_WIDTH-1:0] product [0:HALF_TAPS-1];
    wire signed [ACC_WIDTH-1:0] product_ext [0:HALF_TAPS-1];
    reg  signed [ACC_WIDTH-1:0] accumulator;
    wire signed [ACC_WIDTH-1:0] scaled;
    integer i;
    integer j;

    function signed [COEF_WIDTH-1:0] coefficient;
        input integer index;
        begin
            case (index)
                0: coefficient = C0;
                1: coefficient = C1;
                2: coefficient = C2;
                3: coefficient = C3;
                4: coefficient = C4;
                5: coefficient = C5;
                6: coefficient = C6;
                7: coefficient = C7;
                default: coefficient = {COEF_WIDTH{1'b0}};
            endcase
        end
    endfunction

    genvar g;
    generate
        for (g = 0; g < HALF_TAPS; g = g + 1) begin : gen_pairs
            assign pair_sum[g] = history[g] + history[TAPS-1-g];
            assign product[g]  = pair_sum[g] * coefficient(g);
            assign product_ext[g] = {{(ACC_WIDTH-PROD_WIDTH){product[g][PROD_WIDTH-1]}},
                                     product[g]};
        end
    endgenerate

    always @* begin
        accumulator = {ACC_WIDTH{1'b0}};
        for (j = 0; j < HALF_TAPS; j = j + 1) begin
            accumulator = accumulator + product_ext[j];
        end
    end

    assign scaled = accumulator >>> FRAC_BITS;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (i = 0; i < TAPS; i = i + 1) begin
                history[i] <= {DATA_WIDTH{1'b0}};
            end
            sample_out <= {OUT_WIDTH{1'b0}};
            sample_out_valid <= 1'b0;
            sample_valid_d <= 1'b0;
        end else begin
            sample_valid_d <= sample_valid;
            sample_out_valid <= sample_valid_d;

            if (sample_valid) begin
                history[0] <= sample_in;
                for (i = 1; i < TAPS; i = i + 1) begin
                    history[i] <= history[i-1];
                end
            end

            if (sample_valid_d) begin
                if (scaled > MAX_OUT_EXT) begin
                    sample_out <= MAX_OUT;
                end else if (scaled < MIN_OUT_EXT) begin
                    sample_out <= MIN_OUT;
                end else begin
                    sample_out <= scaled[OUT_WIDTH-1:0];
                end
            end
        end
    end

endmodule

`default_nettype wire
