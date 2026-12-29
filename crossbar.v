module crossbar #(
    parameter DATA_WIDTH = 32
)(
    input wire [5*DATA_WIDTH-1:0] input_data,
    input wire [24:0] grant,
    output reg [5*DATA_WIDTH-1:0] output_data
);
    integer o, i;
    reg selected;
    always @* begin
        output_data = {(5*DATA_WIDTH){1'b0}};
        for (o=0; o<5; o=o+1) begin
            selected = 1'b0;
            for (i=0; i<5; i=i+1) begin
                if (grant[o*5+i] && !selected) begin
                    output_data[o*DATA_WIDTH +: DATA_WIDTH] =
                        input_data[i*DATA_WIDTH +: DATA_WIDTH];
                    selected = 1'b1;
                end
            end
        end
    end
endmodule
