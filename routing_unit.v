module routing_unit (
    input wire [1:0] current_x, current_y,
    input wire [1:0] dest_x, dest_y,
    output reg [2:0] route,
    output reg invalid
);
    localparam NORTH=3'd0, SOUTH=3'd1, EAST=3'd2, WEST=3'd3, LOCAL=3'd4;
    always @* begin
        route = LOCAL;
        invalid = (dest_x > 2) || (dest_y > 2);
        if (!invalid) begin
            if (dest_x > current_x) route = EAST;
            else if (dest_x < current_x) route = WEST;
            else if (dest_y > current_y) route = SOUTH;
            else if (dest_y < current_y) route = NORTH;
        end
    end
endmodule
