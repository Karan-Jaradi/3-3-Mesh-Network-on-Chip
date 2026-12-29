module input_buffer #(
    parameter DATA_WIDTH = 32,
    parameter DEPTH = 8,
    parameter ADDR_WIDTH = (DEPTH <= 1) ? 1 : $clog2(DEPTH),
    parameter COUNT_WIDTH = $clog2(DEPTH + 1)
)(
    input wire clk, input wire rst_n,
    input wire wr_en, input wire rd_en,
    input wire [DATA_WIDTH-1:0] din,
    output wire [DATA_WIDTH-1:0] dout,
    output wire full, output wire empty,
    output wire [COUNT_WIDTH-1:0] count,
    output wire wr_accept, output wire rd_accept,
    output reg overflow, output reg underflow
);
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    reg [ADDR_WIDTH-1:0] wr_ptr, rd_ptr;
    reg [COUNT_WIDTH-1:0] fifo_count;

    assign full = (fifo_count == DEPTH);
    assign empty = (fifo_count == 0);
    assign count = fifo_count;

    // Permit simultaneous read/write while full.
    assign rd_accept = rst_n && rd_en && !empty;
    assign wr_accept = rst_n && wr_en && (!full || rd_accept);
    assign dout = empty ? {DATA_WIDTH{1'b0}} : mem[rd_ptr];

    // Keep memory outside the resettable process for FPGA RAM inference.
    always @(posedge clk) begin
        if (wr_accept)
            mem[wr_ptr] <= din;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
            fifo_count <= 0;
            overflow <= 1'b0;
            underflow <= 1'b0;
        end else begin
            overflow <= wr_en && !wr_accept;
            underflow <= rd_en && !rd_accept;

            if (wr_accept)
                wr_ptr <= (wr_ptr == DEPTH-1) ? 0 : wr_ptr + 1'b1;
            if (rd_accept)
                rd_ptr <= (rd_ptr == DEPTH-1) ? 0 : rd_ptr + 1'b1;

            case ({wr_accept, rd_accept})
                2'b10: fifo_count <= fifo_count + 1'b1;
                2'b01: fifo_count <= fifo_count - 1'b1;
                default: fifo_count <= fifo_count;
            endcase
        end
    end
endmodule
