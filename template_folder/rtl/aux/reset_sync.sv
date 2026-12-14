module reset_sync #(
    parameter RST_LEVEL
)(
    input  logic i_clk,
    input  logic i_rst,
    output logic o_rst
);

//##################################
//    SIGNALS
//##################################

logic [2:0] r_rst_sync;

//##################################
//    RESET
//##################################

generate 
    if (RST_LEVEL == 1'b1) begin
        
        always_ff @(posedge i_clk or posedge i_rst)
        begin
            if (i_rst == 1'b1) begin
        		r_rst_sync <= '1;
        	end else begin
        		r_rst_sync <= {r_rst_sync[1:0], 1'b0};
        	end
        end

    end else begin
        
        always_ff @(posedge i_clk or negedge i_rst)
        begin
            if (i_rst == 1'b0) begin
        		r_rst_sync <= '0;
        	end else begin
        		r_rst_sync <= {r_rst_sync[1:0], 1'b1};
        	end
        end

    end  
endgenerate

//##################################
//    OUTPUT
//##################################

assign o_rst = r_rst_sync[2];

endmodule
