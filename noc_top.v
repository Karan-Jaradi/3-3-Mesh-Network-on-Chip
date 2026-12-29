module noc_top #(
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
    mesh_interconnect #(.MESH_X(MESH_X), .MESH_Y(MESH_Y),
                        .NUM_ROUTERS(NUM_ROUTERS)) mesh (
        .clk(clk), .rst_n(rst_n),
        .pe_tx_data(pe_tx_data), .pe_tx_valid(pe_tx_valid),
        .pe_tx_ready(pe_tx_ready), .pe_rx_data(pe_rx_data),
        .pe_rx_valid(pe_rx_valid), .pe_rx_ready(pe_rx_ready)
    );
endmodule
