module freq_meter #(
    parameter int REF_HZ            = 25_000_000,
    parameter int REF_WINDOW_CYCLES = 25_000,     // 1 ms window for 25 MHz ref
    parameter int CNTR_W            = 32
) (
    input  logic                 i_clk_A,     // stable 25 MHz reference
    input  logic                 i_rst_A_n,

    input  logic                 i_clk_B,     // unknown/variable frequency
    input  logic                 i_rst_B_n,

    output logic                 o_valid,
    output logic [CNTR_W-1:0]    o_y_edges
);

////////////////////////////////////////////////////////////////////////////////
// SIGNALs
////////////////////////////////////////////////////////////////////////////////


localparam COUNT_TICKS = int'(25_000);


localparam COUNT_WIDTH = $clog2(COUNT_TICKS);
logic [COUNT_WIDTH-1:0] c_timer;
logic                   r_trg_timer;
logic                   w_cc_trg_timer;
logic                   w_re_cc_trg_timer;
logic [1:0]             r_return_vld;
logic                   r_valid;
logic [CNTR_W-1:0] y_bin;
logic [CNTR_W-1:0] y_gray;
logic [CNTR_W-1:0] y_fix;
logic [CNTR_W-1:0] w_fix;

(* ASYNC_REG = "TRUE" *) logic [CNTR_W-1:0] gray_sync_1;
(* ASYNC_REG = "TRUE" *) logic [CNTR_W-1:0] gray_sync_2;
function automatic logic [CNTR_W-1:0] gray_to_bin(
    input logic [CNTR_W-1:0] gray
);
    logic [CNTR_W-1:0] bin;
    begin
        bin[CNTR_W-1] = gray[CNTR_W-1];
        for (int i = CNTR_W-2; i >= 0; i--) begin
            bin[i] = bin[i+1] ^ gray[i];
        end
        return bin;
    end
endfunction
logic [CNTR_W-1:0] y_bin_x;
logic [CNTR_W-1:0] r_y_edges;

logic w_rdyA;
logic w_rdyB;


////////////////////////////////////////
//             timer
////////////////////////////////////////

always_ff @(posedge i_clk_A or negedge i_rst_A_n) 
begin
    if (i_rst_A_n == 1'b0) begin
        c_timer     <= '0;
        r_trg_timer <= 1'b0;
    end else begin
        if (c_timer >= COUNT_WIDTH'(COUNT_TICKS)) begin //
            c_timer     <= '0;
            r_trg_timer <= 1'b1;
        end else begin
            c_timer     <= c_timer + 1'b1;
            r_trg_timer <= 1'b0;
        end
    end
end

cross_clock #(
    .SLOWER_2_FASTER ( 1                ),
    .F2S_STREACH     ( 0                )
) cross_clock_rep_BtoA (
    .i_rst_A_n       ( i_rst_A_n       ),
    .i_rst_B_n       ( i_rst_B_n       ),
    .i_clk_A         ( i_clk_A         ),
    .i_signal_clk_A  ( r_trg_timer     ),
    .i_clk_B         ( i_clk_B         ),
    .o_signal_clk_B  ( w_cc_trg_timer  )
);

rising_edge rising_edge_vldB (
    .i_clk   ( i_clk_B            ),
    .i_rst_n ( i_rst_B_n          ),
    .i_data  ( w_cc_trg_timer     ),
    .o_data  ( w_re_cc_trg_timer  )
);


////////////////////////////////////////////////////////////////////////////////
// Y clock domain: free-running Gray counter
////////////////////////////////////////////////////////////////////////////////

always_ff @(posedge i_clk_B or negedge i_rst_B_n) begin
    if (i_rst_B_n == 1'b0) begin
        y_bin  <= '0;
        y_gray <= '0;
        y_fix  <= '0;
    end else begin
        if (w_re_cc_trg_timer == 1'b1) begin
            y_bin  <= '0;
            y_gray <= '0;
            y_fix  <= y_gray;
        end else begin
            y_bin  <= y_bin + 1'b1;
            y_gray <= ((y_bin + 1'b1) >> 1) ^ (y_bin + 1'b1);
        end
    end
end


////////////////////////////////////////////////////////////////////////////////
// X clock domain: synchronize Gray counter from Y domain
////////////////////////////////////////////////////////////////////////////////


always @(posedge i_clk_A or negedge i_rst_A_n) 
begin
    if (i_rst_A_n == 1'b0) begin
        gray_sync_1 <= '0;
        gray_sync_2 <= '0;
        r_return_vld <= '0;
    end else begin
        gray_sync_1     <= y_fix;
        gray_sync_2     <= gray_sync_1;
        r_return_vld[0] <= w_cc_trg_timer;
        r_return_vld[1] <= r_return_vld[0];
    end
end

cross_clock_bus #(
    .DATA_WIDTH      ( CNTR_W    ),
    .SLOWER_2_FASTER ( 0         ),
    .F2S_STREACH     ( 0         )
) inst_cc_freq_div (
    .i_clk_A        ( i_clk_B   ),
    .i_rst_A_n      ( i_rst_B_n ),
    .i_clk_B        ( i_clk_A   ),
    .i_rst_B_n      ( i_rst_A_n ),
    .i_valid_A      ( w_rdyA    ),
    .o_ready_A      ( w_rdyA    ),
    .i_signal_clk_A ( y_fix     ),
    .o_valid_B      ( w_rdyB    ),
    .o_signal_clk_B ( w_fix     )
);

////////////////////////////////////////////////////////////////////////////////
// Gray to binary conversion
////////////////////////////////////////////////////////////////////////////////

assign y_bin_x = gray_to_bin(w_fix);


////////////////////////////////////////////////////////////////////////////////
// X clock domain: measurement window
////////////////////////////////////////////////////////////////////////////////

always @(posedge i_clk_A or negedge i_rst_A_n) 
begin
    if (i_rst_A_n == 1'b0) begin
        r_y_edges     <= '0;
        r_valid       <= 1'b0;
    end else begin
        if (w_rdyB == 1'b1) begin
            r_valid <= 1'b1;
            r_y_edges <= y_bin_x;
        end else begin
            r_valid       <= 1'b0;
        end
    end
end


ila_cc ila_bitA (
	.clk    ( i_clk_A        ), // input wire clk
	.probe0 ( c_timer       ), // input wire [47:0]  probe0  
	.probe1 ( i_signal_clk_A ), // input wire [5:0]  probe1 
	.probe2 ( r_valid    ), // input wire [0:0]  probe2 
	.probe3 ( r_return_vld[0]       ) // input wire [0:0]  probe3 
);

ila_cc ila_bitB (
	.clk    ( i_clk_A              ), // input wire clk
	.probe0 ( y_fix                ), // input wire [47:0]  probe0  
	.probe1 ( 0                    ), // input wire [5:0]  probe1 
	.probe2 ( w_re_cc_trg_timer    ), // input wire [0:0]  probe2 
	.probe3 ( 1'b0                 ) // input wire [0:0]  probe3 
);

ila_cc ila_bitA2 (
	.clk    ( i_clk_A        ), // input wire clk
	.probe0 ( y_bin_x        ), // input wire [47:0]  probe0  
	.probe1 ( r_y_edges[5:0] ), // input wire [5:0]  probe1 
	.probe2 ( w_rdyB         ), // input wire [0:0]  probe2 
	.probe3 ( r_valid        ) // input wire [0:0]  probe3 
);


////////////////////////////////////////////////////////////////////////////////
// out
////////////////////////////////////////////////////////////////////////////////

assign o_valid   = r_valid; 
assign o_y_edges = r_y_edges;

endmodule