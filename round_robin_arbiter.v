module round_robin_arbiter #(
    parameter N = 5,
    parameter PTR_W = (N <= 2) ? 1 : $clog2(N)
)(
    input wire clk, input wire rst_n,
    input wire [N-1:0] request,
    input wire advance,
    output reg [N-1:0] grant
);
    reg [PTR_W-1:0] priority_ptr;
    integer k, idx;
    reg found;
    always @* begin
        grant = {N{1'b0}};
        found = 1'b0;
        idx = 0;
        for (k=0; k<N; k=k+1) begin
            idx = priority_ptr + k;
            if (idx >= N) idx = idx - N;
            if (!found && request[idx]) begin
                grant[idx] = 1'b1;
                found = 1'b1;
            end
        end
    end
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) priority_ptr <= 0;
        else if (advance && (|grant))
            priority_ptr <= (grant[N-1]) ? 0 : first_after_grant(grant);
    end

    function [PTR_W-1:0] first_after_grant;
        input [N-1:0] g;
        integer j;
        reg hit;
        begin
            first_after_grant = 0;
            hit = 1'b0;
            for (j=0; j<N; j=j+1) begin
                if (g[j]) begin
                    if (j == N-1) first_after_grant = 0;
                    else first_after_grant = j + 1;
                    hit = 1'b1;
                end
            end
        end
    endfunction
endmodule
