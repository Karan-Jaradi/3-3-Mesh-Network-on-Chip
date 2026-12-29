module noc_router #(
    parameter DATA_WIDTH = 32,
    parameter FIFO_DEPTH = 8
)(
    input wire clk, input wire rst_n,
    input wire [1:0] current_x, current_y,
    input wire [159:0] in_data,
    input wire [4:0] in_valid,
    output wire [4:0] in_ready,
    output wire [159:0] out_data,
    output wire [4:0] out_valid,
    input wire [4:0] out_ready
);
    localparam NORTH=3'd0, SOUTH=3'd1, EAST=3'd2, WEST=3'd3, LOCAL=3'd4;
    wire [31:0] fifo_dout [0:4];
    wire [4:0] fifo_full, fifo_empty, fifo_wr_en, fifo_rd_en;
    wire [3:0] fifo_count [0:4];
    wire [4:0] fifo_wr_accept, fifo_rd_accept, overflow, underflow;
    wire [2:0] route_candidate [0:4];
    wire route_invalid [0:4];

    reg [4:0] input_locked;
    reg [2:0] locked_route [0:4];
    reg [4:0] output_busy;
    reg [2:0] output_owner [0:4];
    reg [24:0] request;
    wire [24:0] grant;
    wire [4:0] advance;
    wire [159:0] crossbar_input;

    genvar g;
    generate for (g=0; g<5; g=g+1) begin: INPUTS
        input_buffer #(.DATA_WIDTH(DATA_WIDTH), .DEPTH(FIFO_DEPTH)) fifo (
            .clk(clk), .rst_n(rst_n),
            .wr_en(fifo_wr_en[g]), .rd_en(fifo_rd_en[g]),
            .din(in_data[g*DATA_WIDTH +: DATA_WIDTH]),
            .dout(fifo_dout[g]), .full(fifo_full[g]), .empty(fifo_empty[g]),
            .count(fifo_count[g]), .wr_accept(fifo_wr_accept[g]),
            .rd_accept(fifo_rd_accept[g]), .overflow(overflow[g]),
            .underflow(underflow[g])
        );
        routing_unit route_logic (
            .current_x(current_x), .current_y(current_y),
            .dest_x(fifo_dout[g][29:28]), .dest_y(fifo_dout[g][27:26]),
            .route(route_candidate[g]), .invalid(route_invalid[g])
        );
        // Conservative ready: no combinational ready path through the mesh.
        assign in_ready[g] = rst_n && !fifo_full[g];
        assign fifo_wr_en[g] = in_valid[g] && in_ready[g];
    end endgenerate

    integer a, b;
    always @* begin
        request = 25'b0;
        for (a=0; a<5; a=a+1) begin
            if (!fifo_empty[a]) begin
                if (input_locked[a]) begin
                    request[locked_route[a]*5+a] =
                        output_busy[locked_route[a]] &&
                        (output_owner[locked_route[a]] == a);
                end else if ((fifo_dout[a][31:30] == 2'b00) &&
                             !route_invalid[a]) begin
                    request[route_candidate[a]*5+a] = !output_busy[route_candidate[a]];
                end
            end
        end
        for (a=0; a<5; a=a+1) begin
            if (output_busy[a]) begin
                for (b=0; b<5; b=b+1)
                    if (output_owner[a] != b) request[a*5+b] = 1'b0;
            end
        end
    end

    switch_allocator allocator (
        .clk(clk), .rst_n(rst_n), .request(request),
        .advance(advance), .grant(grant)
    );

    assign crossbar_input = {fifo_dout[4],fifo_dout[3],fifo_dout[2],fifo_dout[1],fifo_dout[0]};
    crossbar #(.DATA_WIDTH(DATA_WIDTH)) xbar (
        .input_data(crossbar_input), .grant(grant), .output_data(out_data)
    );

    genvar o, i;
    generate for (o=0; o<5; o=o+1) begin: OUTPUTS
        wire [4:0] row_grant;
        assign row_grant = grant[o*5 +: 5];
        assign out_valid[o] = |row_grant;
    end
    for (i=0; i<5; i=i+1) begin: POPS
        assign fifo_rd_en[i] =
            (grant[0*5+i] && out_ready[0]) ||
            (grant[1*5+i] && out_ready[1]) ||
            (grant[2*5+i] && out_ready[2]) ||
            (grant[3*5+i] && out_ready[3]) ||
            (grant[4*5+i] && out_ready[4]);
    end endgenerate
    assign advance = out_valid & out_ready;

    integer p, q;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            input_locked <= 5'b0;
            output_busy <= 5'b0;
            for (p=0; p<5; p=p+1) begin
                locked_route[p] <= LOCAL;
                output_owner[p] <= 0;
            end
        end else begin
            // Lock packet path only after header has actually transferred.
            for (p=0; p<5; p=p+1) begin
                for (q=0; q<5; q=q+1) begin
                    if (grant[p*5+q] && advance[p] && !input_locked[q]) begin
                        if (fifo_dout[q][31:30] == 2'b00) begin
                            input_locked[q] <= 1'b1;
                            locked_route[q] <= p;
                            output_busy[p] <= 1'b1;
                            output_owner[p] <= q;
                        end
                    end
                    if (grant[p*5+q] && advance[p] && input_locked[q] &&
                        fifo_dout[q][31:30] == 2'b10) begin
                        input_locked[q] <= 1'b0;
                        output_busy[p] <= 1'b0;
                    end
                end
            end
        end
    end
endmodule
