// Self-checking UART loopback testbench.
//
// Two loopback pairs run in parallel:
//   * nominal: TX 50 clocks/bit -> RX 50 clocks/bit (0% error)
//   * error:   TX 50 clocks/bit -> RX 51 clocks/bit (+2% baud error)
//
// The same six bytes are sent through both pairs; each receiver must reproduce
// them exactly.  The testbench fails via $fatal on any mismatch.

`timescale 1ns/1ps
`default_nettype none

module tb_uart;

    localparam integer TX_CPB = 50;
    localparam integer RX_NOMINAL_CPB = 50;
    localparam integer RX_ERROR_CPB = 51;
    localparam integer N_BYTES = 6;

    reg clk;
    reg rst;

    reg [7:0] tx_nom_data;
    reg tx_nom_valid;
    wire tx_nom_line;
    wire tx_nom_busy;

    wire [7:0] rx_nom_data;
    wire rx_nom_valid;
    wire rx_nom_frame_error;

    reg [7:0] tx_err_data;
    reg tx_err_valid;
    wire tx_err_line;
    wire tx_err_busy;

    wire [7:0] rx_err_data;
    wire rx_err_valid;
    wire rx_err_frame_error;

    reg [7:0] test_data [0:N_BYTES-1];
    integer i;
    integer errors_nom;
    integer errors_err;

    uart_tx #(.CLKS_PER_BIT(TX_CPB)) tx_nom (
        .clk(clk),
        .rst(rst),
        .data(tx_nom_data),
        .valid(tx_nom_valid),
        .tx(tx_nom_line),
        .busy(tx_nom_busy)
    );

    uart_rx #(.CLKS_PER_BIT(RX_NOMINAL_CPB)) rx_nom (
        .clk(clk),
        .rst(rst),
        .rx(tx_nom_line),
        .data_out(rx_nom_data),
        .valid(rx_nom_valid),
        .frame_error(rx_nom_frame_error)
    );

    uart_tx #(.CLKS_PER_BIT(TX_CPB)) tx_err (
        .clk(clk),
        .rst(rst),
        .data(tx_err_data),
        .valid(tx_err_valid),
        .tx(tx_err_line),
        .busy(tx_err_busy)
    );

    uart_rx #(.CLKS_PER_BIT(RX_ERROR_CPB)) rx_err (
        .clk(clk),
        .rst(rst),
        .rx(tx_err_line),
        .data_out(rx_err_data),
        .valid(rx_err_valid),
        .frame_error(rx_err_frame_error)
    );

    always #5 clk = ~clk;

    initial begin
        test_data[0] = 8'h55;
        test_data[1] = 8'hA3;
        test_data[2] = 8'h00;
        test_data[3] = 8'hFF;
        test_data[4] = 8'h7E;
        test_data[5] = 8'h81;

        clk = 1'b0;
        rst = 1'b1;
        tx_nom_data = 8'h00;
        tx_nom_valid = 1'b0;
        tx_err_data = 8'h00;
        tx_err_valid = 1'b0;
        errors_nom = 0;
        errors_err = 0;

        repeat (3) @(negedge clk);
        rst = 1'b0;
        repeat (2) @(negedge clk);

        for (i = 0; i < N_BYTES; i = i + 1) begin
            while (tx_nom_busy || tx_err_busy) @(negedge clk);

            @(negedge clk);
            tx_nom_data = test_data[i];
            tx_nom_valid = 1'b1;
            tx_err_data = test_data[i];
            tx_err_valid = 1'b1;

            @(negedge clk);
            tx_nom_valid = 1'b0;
            tx_err_valid = 1'b0;

            while (!rx_nom_valid) @(negedge clk);
            if (rx_nom_data !== test_data[i] || rx_nom_frame_error) begin
                errors_nom = errors_nom + 1;
                $display("NOMINAL MISMATCH byte %0d: got %02h expected %02h frame_error=%0b",
                         i, rx_nom_data, test_data[i], rx_nom_frame_error);
            end

            while (!rx_err_valid) @(negedge clk);
            if (rx_err_data !== test_data[i] || rx_err_frame_error) begin
                errors_err = errors_err + 1;
                $display("ERROR MISMATCH byte %0d: got %02h expected %02h frame_error=%0b",
                         i, rx_err_data, test_data[i], rx_err_frame_error);
            end

            @(negedge clk);
        end

        repeat (10) @(negedge clk);

        if (errors_nom == 0 && errors_err == 0) begin
            $display("UART TEST PASSED (%0d bytes, nominal CPB=%0d/%0d, error CPB=%0d/%0d)",
                     N_BYTES, TX_CPB, RX_NOMINAL_CPB, TX_CPB, RX_ERROR_CPB);
        end else begin
            $fatal(1, "UART TEST FAILED: nominal=%0d error=%0d mismatches",
                   errors_nom, errors_err);
        end

        $finish;
    end

endmodule

`default_nettype wire
