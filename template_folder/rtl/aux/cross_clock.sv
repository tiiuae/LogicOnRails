
module cross_clock #(
    parameter SLOWER_2_FASTER = 1,
    parameter F2S_STREACH = 1,
    parameter FAST = 1,
    parameter SLOW = 1
) (
    input  logic i_rst_A_n,
    input  logic i_rst_B_n,
    input  logic i_clk_A,
    input  logic i_signal_clk_A,
    input  logic i_clk_B,
    output logic o_signal_clk_B
);

/////////////////////////////////////////////////////////////////////////////////////
// SIGNALS                                                                         //
/////////////////////////////////////////////////////////////////////////////////////
logic       w_result;
logic       r_sync_A;
logic [1:0] r_meta;

generate
if (SLOWER_2_FASTER) begin : slow_to_fast
/////////////////////////////////////////////////////////////////////////////////////
// SLOWER TO FASTER                                                                //
/////////////////////////////////////////////////////////////////////////////////////
    //SIGNAL

    always_ff @(posedge i_clk_A or negedge i_rst_A_n)
    begin
        if (i_rst_A_n == 1'b0) begin
            r_sync_A <= 1'b0;
        end else begin
            r_sync_A <= i_signal_clk_A;
        end 
    end 
    
end else begin : fast_to_slow
/////////////////////////////////////////////////////////////////////////////////////
// FASTER TO SLOWER                                                                //
/////////////////////////////////////////////////////////////////////////////////////
    if (F2S_STREACH) begin
        //SIGNAL
        localparam int RATE = (2*FAST + SLOW - 1)/SLOW;
        localparam int COUNTER_RATE = $clog2(RATE + 1);
        logic [COUNTER_RATE-1:0] c_counter;
        logic w_faster_stretch;
        logic r_faster_stretch; 
    
        //FASTER COUNTER
        always_ff @(posedge i_clk_A or negedge i_rst_A_n)
        begin
            if(i_rst_A_n == 1'b0) begin
                c_counter        <= 'b0;
                r_faster_stretch <= 1'b0;
                r_sync_A         <= 1'b0;
            end else begin
                if(i_signal_clk_A == 1'b1) begin
                    c_counter <= COUNTER_RATE'(RATE);
                end else if(c_counter > 0) begin
                    c_counter <= c_counter - 1'b1;
                end
                r_faster_stretch <= w_faster_stretch;
                r_sync_A         <= r_faster_stretch;
            end
        end
    
        //STRETCH
        assign w_faster_stretch = (c_counter > 0)? 1'b1 : 1'b0;
    
    end else begin

        logic r_lock_A;
        logic r_release_A;
        logic r_metaAB;
        logic r_metaBA;

        always_ff @(posedge i_clk_A or negedge i_rst_A_n)
        begin
            if(i_rst_A_n == 1'b0) begin
                r_lock_A <= 1'b0;
            end else begin
                if (r_release_A == 1'b1) begin
                    r_lock_A <= 1'b0;
                end else if (r_lock_A == 1'b0) begin
                    r_lock_A <= i_signal_clk_A;
                end
            end
        end

        always_ff @(posedge i_clk_B or negedge i_rst_B_n)
        begin
            if (i_rst_B_n == 1'b0) begin
                r_metaAB <= 1'b0;
                r_sync_A <= 1'b0;
            end else begin
                r_metaAB  <= r_lock_A;
                r_sync_A  <= r_metaAB;
            end 
        end 

        always_ff @(posedge i_clk_A or negedge i_rst_A_n)
        begin
            if (i_rst_A_n == 1'b0) begin
                r_metaBA    <= 1'b0;
                r_release_A <= 1'b0;
            end else begin
                r_metaBA    <= r_sync_A;
                r_release_A <= r_metaBA;
            end 
        end 

    end

end
endgenerate

/////////////////////////////////////////////////////////////////////////////////////
// OUTPUT                                                                          //
/////////////////////////////////////////////////////////////////////////////////////

always_ff @(posedge i_clk_B or negedge i_rst_B_n)
begin
    if (i_rst_B_n == 1'b0) begin
        r_meta <= '0;
    end else begin
        r_meta[0] <= r_sync_A;
        r_meta[1] <= r_meta[0];
    end 
end 
assign w_result = r_meta[1];


assign o_signal_clk_B = w_result;

generate
    if (!SLOWER_2_FASTER && F2S_STREACH) begin : g_param_check
        initial begin
            if (FAST <= 0 || SLOW <= 0 || SLOW > FAST)
                $fatal(1, "[%m] Invalid parameters: FAST=%0d SLOW=%0d",
                       FAST, SLOW);
        end
    end
endgenerate

endmodule
