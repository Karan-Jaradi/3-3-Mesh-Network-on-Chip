module mesh_interconnect #(
    parameter MESH_X = 3,
    parameter MESH_Y = 3,
    parameter NUM_ROUTERS = MESH_X*MESH_Y
)(
    input wire clk, input wire rst_n,
    input wire [NUM_ROUTERS*32-1:0] pe_tx_data,
    input wire [NUM_ROUTERS-1:0] pe_tx_valid,
    output wire [NUM_ROUTERS-1:0] pe_tx_ready,
    output wire [NUM_ROUTERS*32-1:0] pe_rx_data,
    output wire [NUM_ROUTERS-1:0] pe_rx_valid,
    input wire [NUM_ROUTERS-1:0] pe_rx_ready
);
    wire [159:0] r_in_data [0:NUM_ROUTERS-1];
    wire [4:0] r_in_valid [0:NUM_ROUTERS-1], r_in_ready [0:NUM_ROUTERS-1];
    wire [159:0] r_out_data [0:NUM_ROUTERS-1];
    wire [4:0] r_out_valid [0:NUM_ROUTERS-1], r_out_ready [0:NUM_ROUTERS-1];

    genvar x,y;
    generate for (y=0; y<MESH_Y; y=y+1) begin: ROW
        for (x=0; x<MESH_X; x=x+1) begin: COL
            localparam integer IDX = y*MESH_X+x;
            localparam [1:0] X_COORD = x;
            localparam [1:0] Y_COORD = y;
            noc_router router (
                .clk(clk), .rst_n(rst_n),
                .current_x(X_COORD), .current_y(Y_COORD),
                .in_data(r_in_data[IDX]), .in_valid(r_in_valid[IDX]),
                .in_ready(r_in_ready[IDX]), .out_data(r_out_data[IDX]),
                .out_valid(r_out_valid[IDX]), .out_ready(r_out_ready[IDX])
            );

            // Local PE port is port 4.
            assign r_in_data[IDX][159:128] = pe_tx_data[IDX*32 +: 32];
            assign r_in_valid[IDX][4] = pe_tx_valid[IDX];
            assign pe_tx_ready[IDX] = r_in_ready[IDX][4];
            assign pe_rx_data[IDX*32 +: 32] = r_out_data[IDX][159:128];
            assign pe_rx_valid[IDX] = r_out_valid[IDX][4];
            assign r_out_ready[IDX][4] = pe_rx_ready[IDX];

            if (y>0) begin: HAS_N
                localparam integer N = (y-1)*MESH_X+x;
                assign r_in_data[IDX][31:0] = r_out_data[N][63:32];
                assign r_in_valid[IDX][0] = r_out_valid[N][1];
                assign r_out_ready[IDX][0] = r_in_ready[N][1];
            end else begin: EDGE_N
                assign r_in_data[IDX][31:0]=0;
                assign r_in_valid[IDX][0]=0;
                assign r_out_ready[IDX][0]=0;
            end

            if (y<MESH_Y-1) begin: HAS_S
                localparam integer S = (y+1)*MESH_X+x;
                assign r_in_data[IDX][63:32] = r_out_data[S][31:0];
                assign r_in_valid[IDX][1] = r_out_valid[S][0];
                assign r_out_ready[IDX][1] = r_in_ready[S][0];
            end else begin: EDGE_S
                assign r_in_data[IDX][63:32]=0;
                assign r_in_valid[IDX][1]=0;
                assign r_out_ready[IDX][1]=0;
            end

            if (x<MESH_X-1) begin: HAS_E
                localparam integer E = y*MESH_X+x+1;
                assign r_in_data[IDX][95:64] = r_out_data[E][127:96];
                assign r_in_valid[IDX][2] = r_out_valid[E][3];
                assign r_out_ready[IDX][2] = r_in_ready[E][3];
            end else begin: EDGE_E
                assign r_in_data[IDX][95:64]=0;
                assign r_in_valid[IDX][2]=0;
                assign r_out_ready[IDX][2]=0;
            end

            if (x>0) begin: HAS_W
                localparam integer W = y*MESH_X+x-1;
                assign r_in_data[IDX][127:96] = r_out_data[W][95:64];
                assign r_in_valid[IDX][3] = r_out_valid[W][2];
                assign r_out_ready[IDX][3] = r_in_ready[W][2];
            end else begin: EDGE_W
                assign r_in_data[IDX][127:96]=0;
                assign r_in_valid[IDX][3]=0;
                assign r_out_ready[IDX][3]=0;
            end
        end
    end endgenerate
endmodule
