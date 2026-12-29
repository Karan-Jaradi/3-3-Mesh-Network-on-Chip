module switch_allocator (
    input wire clk, input wire rst_n,
    input wire [24:0] request,
    input wire [4:0] advance,
    output reg [24:0] grant
);
    reg [2:0] input_priority [0:4];
    reg [2:0] output_priority;
    reg [4:0] used_inputs;
    integer oi, ii, o, i, start_o, start_i;
    reg found;
    reg [24:0] stalled_grant;   // grants offered last cycle but not accepted
    reg [24:0] eligible;

    // Greedy maximal matching: each output and input is granted at most once.
    always @* begin
        grant = 25'b0;
        used_inputs = 5'b0;
        // A stalled output keeps its winner, so data stays stable until ready.
        eligible = request;
        for (oi=0; oi<5; oi=oi+1)
            if (|stalled_grant[oi*5 +: 5])
                eligible[oi*5 +: 5] = request[oi*5 +: 5] & stalled_grant[oi*5 +: 5];
        for (oi=0; oi<5; oi=oi+1) begin
            start_o = output_priority + oi;
            if (start_o >= 5) start_o = start_o - 5;
            found = 1'b0;
            for (ii=0; ii<5; ii=ii+1) begin
                start_i = input_priority[start_o] + ii;
                if (start_i >= 5) start_i = start_i - 5;
                if (!found && eligible[start_o*5+start_i] && !used_inputs[start_i]) begin
                    grant[start_o*5+start_i] = 1'b1;
                    used_inputs[start_i] = 1'b1;
                    found = 1'b1;
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            output_priority <= 0;
            stalled_grant <= 25'b0;
            for (o=0; o<5; o=o+1) input_priority[o] <= 0;
        end else begin
            // Rotate the output scan only after a completed transfer.
            if (|advance)
                output_priority <= (output_priority == 4) ? 0 : output_priority + 1'b1;
            for (o=0; o<5; o=o+1)
                stalled_grant[o*5 +: 5] <= advance[o] ? 5'b0 : grant[o*5 +: 5];
            for (o=0; o<5; o=o+1) begin
                if (advance[o]) begin
                    for (i=0; i<5; i=i+1) begin
                        if (grant[o*5+i])
                            input_priority[o] <= (i == 4) ? 0 : i + 1;
                    end
                end
            end
        end
    end
endmodule
