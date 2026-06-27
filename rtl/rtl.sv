module axi_lite_slave(

    input logic clk,
    input logic rst,

    // Write Address Channel
    input logic [3:0] awaddr,
    input logic awvalid,
    output logic awready,

    // Write Data Channel
    input logic [31:0] wdata,
    input logic wvalid,
    output logic wready,

    // Write Response Channel
    output logic bvalid,
    input logic bready,

    // Read Address Channel
    input logic [3:0] araddr,
    input logic arvalid,
    output logic arready,

    // Read Data Channel
    output logic [31:0] rdata,
    output logic rvalid,
    input logic rready

);

logic [31:0] reg0;
logic [31:0] reg1;
logic [31:0] reg2;
logic [31:0] reg3;

always_ff @(posedge clk) begin

    if(rst) begin

        awready <= 0;
        wready  <= 0;
        bvalid  <= 0;

        arready <= 0;
        rvalid  <= 0;
        rdata   <= 0;

        reg0 <= 0;
        reg1 <= 0;
        reg2 <= 0;
        reg3 <= 0;

    end

    else begin

        // Always ready
        awready <= 1;
        wready  <= 1;
        arready <= 1;

        //--------------------------
        // WRITE CHANNEL
        //--------------------------

        if(awvalid && awready &&
           wvalid  && wready) begin

            case(awaddr)

                4'h0: reg0 <= wdata;
                4'h4: reg1 <= wdata;
                4'h8: reg2 <= wdata;
                4'hC: reg3 <= wdata;

            endcase

            bvalid <= 1;
        end

        if(bvalid && bready)
            bvalid <= 0;

        //--------------------------
        // READ CHANNEL
        //--------------------------

        if(arvalid && arready) begin

            case(araddr)

                4'h0: rdata <= reg0;
                4'h4: rdata <= reg1;
                4'h8: rdata <= reg2;
                4'hC: rdata <= reg3;

                default: rdata <= 32'hDEADBEEF;

            endcase

            rvalid <= 1;
        end

        if(rvalid && rready)
            rvalid <= 0;
		// Assertion checks


    end

end
 @(posedge clk)
 disable iff(rst)
 awvalid |-> !$isunknown(awaddr);
endproperty

assert property(p_awaddr_no_x);

property p_wdata_no_x;
 @(posedge clk)
 disable iff(rst)
 wvalid |-> !$isunknown(wdata);
endproperty

assert property(p_wdata_no_x);

property p_rdata_no_x;
 @(posedge clk)
 disable iff(rst)
 rvalid |-> !$isunknown(rdata);
endproperty

assert property(p_rdata_no_x);

endmodule
