module scanout_status (
    input logic clk, reset, swap_ack_toggle,
    output logic swap_ack_sync
);
    // this is only a two-flop level synchronizer for the swap toggle.
    (* ASYNC_REG = "TRUE" *) logic ack_meta;
    always_ff @(posedge clk) begin
        if (reset) begin ack_meta <= 0; swap_ack_sync <= 0; end
        else begin ack_meta <= swap_ack_toggle; swap_ack_sync <= ack_meta; end
    end
endmodule
