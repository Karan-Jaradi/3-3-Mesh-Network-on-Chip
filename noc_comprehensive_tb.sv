`timescale 1ns/1ps

module noc_tb;

    // ============================================================
    // 3x3 MESH NoC SIGNALS
    // ============================================================

    reg clk;
    reg rst_n;

    reg [287:0] pe_tx_data;
    reg [8:0] pe_tx_valid;
    wire [8:0] pe_tx_ready;

    wire [287:0] pe_rx_data;
    wire [8:0] pe_rx_valid;
    reg [8:0] pe_rx_ready;

    noc_top #(
        .MESH_X(3),
        .MESH_Y(3),
        .NUM_ROUTERS(9)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .pe_tx_data(pe_tx_data),
        .pe_tx_valid(pe_tx_valid),
        .pe_tx_ready(pe_tx_ready),
        .pe_rx_data(pe_rx_data),
        .pe_rx_valid(pe_rx_valid),
        .pe_rx_ready(pe_rx_ready)
    );

    // ============================================================
    // STANDALONE FIFO TEST INSTANCE
    // ============================================================

    reg fifo_rst_n;
    reg fifo_wr_en, fifo_rd_en;
    reg [31:0] fifo_din;

    wire [31:0] fifo_dout;
    wire fifo_full, fifo_empty;
    wire [3:0] fifo_count;

    wire fifo_wr_accept, fifo_rd_accept;
    wire fifo_overflow, fifo_underflow;

    input_buffer #(
        .DATA_WIDTH(32),
        .DEPTH(8)
    ) fifo_test_dut (
        .clk(clk),
        .rst_n(fifo_rst_n),
        .wr_en(fifo_wr_en),
        .rd_en(fifo_rd_en),
        .din(fifo_din),
        .dout(fifo_dout),
        .full(fifo_full),
        .empty(fifo_empty),
        .count(fifo_count),
        .wr_accept(fifo_wr_accept),
        .rd_accept(fifo_rd_accept),
        .overflow(fifo_overflow),
        .underflow(fifo_underflow)
    );

    // ============================================================
    // SCOREBOARD
    // ============================================================

    localparam MAX_EXPECTED = 1000;

    reg [31:0] expected_data [0:MAX_EXPECTED-1];
    integer expected_dest [0:MAX_EXPECTED-1];
    reg expected_valid [0:MAX_EXPECTED-1];

    integer expected_count;
    integer passed_flits;
    integer failed_flits;
    integer unexpected_flits;

    integer fifo_test_failures;
    integer backpressure_failures;

    integer matched_index;
    reg matched;

    // ============================================================
    // FUNCTIONAL COVERAGE COUNTERS
    // ============================================================

    integer route_north;
    integer route_south;
    integer route_east;
    integer route_west;
    integer route_local;

    reg src_dest_seen [0:8][0:8];
    integer unique_src_dest_pairs;

    integer i, j;
    integer cycle_count;
    integer packet_id;
    integer timeout_hit;

    // ============================================================
    // CLOCK GENERATION
    // ============================================================

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // ============================================================
    // ADD EXPECTED FLIT
    // ============================================================

    task automatic add_expected;
        input integer destination;
        input [31:0] data;

        integer slot;

        begin
            if (expected_count >= MAX_EXPECTED) begin
                $display("ERROR: Scoreboard capacity exceeded");
                failed_flits = failed_flits + 1;
            end
            else begin
                slot = expected_count;

                expected_data[slot] = data;
                expected_dest[slot] = destination;
                expected_valid[slot] = 1'b1;

                expected_count = expected_count + 1;
            end
        end
    endtask

    // ============================================================
    // SCOREBOARD MONITOR
    // ============================================================

    always @(posedge clk) begin
        if (rst_n) begin

            for (integer d = 0; d < 9; d = d + 1) begin

                if (pe_rx_valid[d] && pe_rx_ready[d]) begin

                    matched = 1'b0;
                    matched_index = -1;

                    for (integer k = 0; k < MAX_EXPECTED; k = k + 1) begin

                        if (!matched &&
                            expected_valid[k] &&
                            expected_dest[k] == d &&
                            expected_data[k] ===
                            pe_rx_data[d*32 +: 32]) begin

                            matched = 1'b1;
                            matched_index = k;

                        end
                    end

                    if (matched) begin

                        expected_valid[matched_index] = 1'b0;
                        passed_flits = passed_flits + 1;

                        $display(
                            "PASS: PE %0d received %08h",
                            d,
                            pe_rx_data[d*32 +: 32]
                        );

                    end
                    else begin

                        failed_flits = failed_flits + 1;
                        unexpected_flits = unexpected_flits + 1;

                        $display(
                            "FAIL: Unexpected flit %08h at PE %0d",
                            pe_rx_data[d*32 +: 32],
                            d
                        );

                    end
                end
            end
        end
    end

    // ============================================================
    // SEND ONE FLIT
    // ============================================================

    task automatic send_flit;
        input integer source;
        input [31:0] data;

        begin

            @(negedge clk);

            pe_tx_data[source*32 +: 32] = data;
            pe_tx_valid[source] = 1'b1;

            do begin
                @(posedge clk);
            end
            while (pe_tx_ready[source] !== 1'b1);

            @(negedge clk);

            pe_tx_valid[source] = 1'b0;
            pe_tx_data[source*32 +: 32] = 32'b0;

        end
    endtask

    // ============================================================
    // SEND ONE PACKET
    // ============================================================

    task automatic send_packet;

        input integer source;
        input integer destination;
        input integer id;

        reg [1:0] sx, sy, dx, dy;

        reg [31:0] header_flit;
        reg [31:0] body_flit;
        reg [31:0] tail_flit;

        reg [29:0] body_payload;
        reg [29:0] tail_payload;

        begin

            sx = source % 3;
            sy = source / 3;

            dx = destination % 3;
            dy = destination / 3;

            header_flit = {
                2'b00,
                dx,
                dy,
                sx,
                sy,
                id[7:0],
                14'b0
            };

            body_payload = {14'h1357, id[7:0], 8'hA5};
            tail_payload = {14'h2ACE, id[7:0], 8'h5A};

            body_flit = {2'b01, body_payload};
            tail_flit = {2'b10, tail_payload};

            // Add expected data
            add_expected(destination, header_flit);
            add_expected(destination, body_flit);
            add_expected(destination, tail_flit);

            // First-hop route coverage
            if (dx > sx)
                route_east = route_east + 1;
            else if (dx < sx)
                route_west = route_west + 1;
            else if (dy > sy)
                route_south = route_south + 1;
            else if (dy < sy)
                route_north = route_north + 1;
            else
                route_local = route_local + 1;

            // Source-destination pair coverage
            if (!src_dest_seen[source][destination]) begin

                src_dest_seen[source][destination] = 1'b1;

                unique_src_dest_pairs =
                    unique_src_dest_pairs + 1;

            end

            $display(
                "SEND: Packet %0d Source=%0d Destination=%0d",
                id, source, destination
            );

            send_flit(source, header_flit);
            send_flit(source, body_flit);
            send_flit(source, tail_flit);

        end
    endtask

    // ============================================================
    // FIFO TEST
    // ============================================================

    task automatic run_fifo_test;

        integer n;
        reg [31:0] expected_value;

        begin

            $display("\n========== FIFO TEST START ==========");

            fifo_rst_n = 0;
            fifo_wr_en = 0;
            fifo_rd_en = 0;
            fifo_din = 0;

            repeat (2) @(posedge clk);

            @(negedge clk);
            fifo_rst_n = 1;

            #1;

            // Empty condition
            if (fifo_empty !== 1'b1 || fifo_count !== 0) begin

                $display("FIFO FAIL: Reset/empty condition");

                fifo_test_failures =
                    fifo_test_failures + 1;

            end
            else
                $display("FIFO PASS: Reset/empty condition");

            // Underflow
            @(negedge clk);
            fifo_rd_en = 1;

            @(posedge clk);
            #1;

            if (fifo_underflow !== 1'b1) begin

                $display("FIFO FAIL: Underflow");

                fifo_test_failures =
                    fifo_test_failures + 1;

            end
            else
                $display("FIFO PASS: Underflow detected");

            @(negedge clk);
            fifo_rd_en = 0;

            // Fill FIFO
            for (n = 0; n < 8; n = n + 1) begin

                @(negedge clk);

                fifo_din = n;
                fifo_wr_en = 1;

                @(posedge clk);
                #1;

                @(negedge clk);
                fifo_wr_en = 0;

            end

            #1;

            if (fifo_full !== 1'b1 || fifo_count !== 8) begin

                $display("FIFO FAIL: Full condition");

                fifo_test_failures =
                    fifo_test_failures + 1;

            end
            else
                $display("FIFO PASS: Full condition at count 8");

            // Overflow
            @(negedge clk);

            fifo_din = 32'hDEAD0008;
            fifo_wr_en = 1;

            @(posedge clk);
            #1;

            if (fifo_overflow !== 1'b1 || fifo_count !== 8) begin

                $display("FIFO FAIL: Overflow");

                fifo_test_failures =
                    fifo_test_failures + 1;

            end
            else
                $display("FIFO PASS: Overflow detected");

            @(negedge clk);
            fifo_wr_en = 0;

            // Simultaneous read/write while full
            @(negedge clk);

            fifo_rd_en = 1;
            fifo_wr_en = 1;
            fifo_din = 32'd8;

            if (fifo_dout !== 32'd0) begin

                $display("FIFO FAIL: First data incorrect");

                fifo_test_failures =
                    fifo_test_failures + 1;

            end

            @(posedge clk);
            #1;

            if (fifo_count !== 8) begin

                $display("FIFO FAIL: Simultaneous read/write count");

                fifo_test_failures =
                    fifo_test_failures + 1;

            end
            else
                $display("FIFO PASS: Simultaneous read/write");

            @(negedge clk);

            fifo_rd_en = 0;
            fifo_wr_en = 0;

            // Check FIFO ordering
            for (n = 1; n <= 8; n = n + 1) begin

                @(negedge clk);

                fifo_rd_en = 1;

                #1;

                expected_value = n;

                if (fifo_dout !== expected_value) begin

                    $display(
                        "FIFO FAIL: Expected %0d, received %08h",
                        expected_value,
                        fifo_dout
                    );

                    fifo_test_failures =
                        fifo_test_failures + 1;

                end

                @(posedge clk);
                #1;

                @(negedge clk);
                fifo_rd_en = 0;

            end

            #1;

            if (fifo_empty !== 1'b1 || fifo_count !== 0) begin

                $display("FIFO FAIL: Drain/empty condition");

                fifo_test_failures =
                    fifo_test_failures + 1;

            end
            else
                $display("FIFO PASS: Drain/order/empty");

            $display("========== FIFO TEST END ==========\n");

        end
    endtask

    // ============================================================
    // WAIT FOR ALL EXPECTED FLITS
    // ============================================================

    task automatic wait_for_all_packets;

        input integer max_cycles;

        integer c;
        integer pending;

        begin

            c = 0;
            pending = 1;

            while ((pending != 0) && (c < max_cycles)) begin

                @(posedge clk);
                #1;

                pending = 0;

                for (integer m = 0; m < expected_count; m = m + 1) begin

                    if (expected_valid[m])
                        pending = pending + 1;

                end

                c = c + 1;

            end

            cycle_count = cycle_count + c;

            if (pending != 0) begin

                timeout_hit = 1;

                $display(
                    "ERROR: Drain timeout; %0d flits pending",
                    pending
                );

            end

        end
    endtask

    // ============================================================
    // MAIN TEST SEQUENCE
    // ============================================================

    initial begin

        // Initialize NoC
        rst_n = 0;

        pe_tx_data = 0;
        pe_tx_valid = 0;
        pe_rx_ready = 9'h1FF;

        // Initialize FIFO
        fifo_rst_n = 0;
        fifo_wr_en = 0;
        fifo_rd_en = 0;
        fifo_din = 0;

        // Initialize scoreboard
        expected_count = 0;
        passed_flits = 0;
        failed_flits = 0;
        unexpected_flits = 0;

        fifo_test_failures = 0;
        backpressure_failures = 0;

        // Initialize coverage
        route_north = 0;
        route_south = 0;
        route_east = 0;
        route_west = 0;
        route_local = 0;

        unique_src_dest_pairs = 0;

        cycle_count = 0;
        timeout_hit = 0;

        for (i = 0; i < MAX_EXPECTED; i = i + 1)
            expected_valid[i] = 0;

        for (i = 0; i < 9; i = i + 1) begin
            for (j = 0; j < 9; j = j + 1) begin
                src_dest_seen[i][j] = 0;
            end
        end

        $display("\n============================================");
        $display("       3x3 MESH NoC COMPREHENSIVE TESTS");
        $display("============================================");

        // Release reset
        repeat (5) @(posedge clk);

        @(negedge clk);

        rst_n = 1;

        $display("[%0t] NoC reset released", $time);

        // --------------------------------------------------------
        // TEST A: FIFO
        // --------------------------------------------------------

        run_fifo_test();

        // --------------------------------------------------------
        // TEST B: DIRECTED ROUTING
        // --------------------------------------------------------

        $display("\n========== DIRECTED ROUTING TEST ==========");

        packet_id = 1;

        send_packet(4, 1, packet_id); packet_id = packet_id + 1;
        send_packet(4, 7, packet_id); packet_id = packet_id + 1;
        send_packet(4, 5, packet_id); packet_id = packet_id + 1;
        send_packet(4, 3, packet_id); packet_id = packet_id + 1;
        send_packet(4, 4, packet_id); packet_id = packet_id + 1;

        wait_for_all_packets(3000);

        // --------------------------------------------------------
        // TEST C: BOUNDARY ROUTERS
        // --------------------------------------------------------

        $display("\n========== BOUNDARY ROUTER TEST ==========");

        send_packet(0, 8, packet_id); packet_id = packet_id + 1;
        send_packet(2, 6, packet_id); packet_id = packet_id + 1;
        send_packet(6, 2, packet_id); packet_id = packet_id + 1;
        send_packet(8, 0, packet_id); packet_id = packet_id + 1;

        send_packet(1, 7, packet_id); packet_id = packet_id + 1;
        send_packet(3, 5, packet_id); packet_id = packet_id + 1;
        send_packet(5, 3, packet_id); packet_id = packet_id + 1;
        send_packet(7, 1, packet_id); packet_id = packet_id + 1;

        wait_for_all_packets(3000);

        // --------------------------------------------------------
        // TEST D: SIMULTANEOUS TRAFFIC AND CONGESTION
        // --------------------------------------------------------

        $display("\n========== SIMULTANEOUS / CONGESTION TEST ==========");

        fork
            send_packet(0, 8, packet_id);
            send_packet(2, 8, packet_id + 1);
            send_packet(6, 8, packet_id + 2);
            send_packet(4, 8, packet_id + 3);
        join

        packet_id = packet_id + 4;

        wait_for_all_packets(5000);

        // --------------------------------------------------------
        // TEST E: BACKPRESSURE
        // --------------------------------------------------------

        $display("\n========== BACKPRESSURE TEST ==========");

        pe_rx_ready[8] = 0;

        fork

            send_packet(0, 8, packet_id);

            begin : backpressure_checker

                reg [31:0] held_data;

                wait (pe_rx_valid[8] === 1'b1);

                // Let data settle: never sample on the edge that raised valid.
                @(negedge clk);

                held_data = pe_rx_data[8*32 +: 32];

                repeat (5) begin

                    @(posedge clk);
                    #1;

                    if ((pe_rx_valid[8] !== 1'b1) ||
                        (pe_rx_data[8*32 +: 32] !== held_data)) begin

                        $display(
                            "BACKPRESSURE FAIL: Valid/data changed while ready=0"
                        );

                        backpressure_failures =
                            backpressure_failures + 1;

                    end

                end

                if (backpressure_failures == 0)
                    $display(
                        "BACKPRESSURE PASS: PE 8 valid/data held while not ready"
                    );

                pe_rx_ready[8] = 1;

            end

        join

        packet_id = packet_id + 1;

        wait_for_all_packets(5000);

        // --------------------------------------------------------
        // TEST F: MULTI-ROUTER TRAFFIC
        // --------------------------------------------------------

        $display("\n========== MULTI-ROUTER TRAFFIC TEST ==========");

        fork

            send_packet(0, 2, packet_id);
            send_packet(2, 8, packet_id + 1);
            send_packet(6, 0, packet_id + 2);
            send_packet(8, 6, packet_id + 3);
            send_packet(4, 5, packet_id + 4);

        join

        packet_id = packet_id + 5;

        wait_for_all_packets(5000);

        // Final drain
        wait_for_all_packets(5000);

        // ========================================================
        // FINAL REPORT
        // ========================================================

        $display("\n============================================");
        $display("              FINAL NoC REPORT");
        $display("============================================");

        $display("Expected flits : %0d", expected_count);
        $display("Passed flits   : %0d", passed_flits);
        $display("Failed flits   : %0d", failed_flits);

        $display("FIFO test failures      : %0d", fifo_test_failures);
        $display("Backpressure failures   : %0d", backpressure_failures);

        begin

            integer pending_final;

            pending_final = 0;

            for (i = 0; i < expected_count; i = i + 1) begin
                if (expected_valid[i])
                    pending_final = pending_final + 1;
            end

            $display("Pending flits  : %0d", pending_final);

        end

        $display("\nFunctional coverage:");

        $display("North : %0d", route_north);
        $display("South : %0d", route_south);
        $display("East  : %0d", route_east);
        $display("West  : %0d", route_west);
        $display("Local : %0d", route_local);

        $display(
            "Unique source/destination pairs: %0d / 81",
            unique_src_dest_pairs
        );

        $display("Drain wait cycles: %0d", cycle_count);

        if ((failed_flits == 0) &&
            (passed_flits == expected_count) &&
            (fifo_test_failures == 0) &&
            (backpressure_failures == 0) &&
            (timeout_hit == 0)) begin

            $display("\nTEST STATUS: PASS");

        end
        else begin

            $display("\nTEST STATUS: FAIL");

        end

        $display("============================================");

        #20;

        $finish;

    end

    // ============================================================
    // GLOBAL WATCHDOG
    // ============================================================

    initial begin

        #200000;

        $display("FATAL: Global testbench watchdog expired");

        $finish;

    end

endmodule