// expose completed hardware-render statistics through one 32-bit gpio input.
module hw_stats_mux (
    input wire [2:0] select,
    input wire frame_done_toggle,
    input wire [31:0] frame_index,
    input wire [31:0] tested_pixels,
    input wire [31:0] covered_pixels,
    input wire [63:0] render_cycles,
    input wire [63:0] display_wait_cycles,
    input wire [31:0] expected_checksum,
    output wire [31:0] status
);
    reg [30:0] value;
    always @* begin
        case (select)
            3'd0: value = frame_index[30:0];
            3'd1: value = tested_pixels[30:0];
            3'd2: value = covered_pixels[30:0];
            3'd3: value = render_cycles[30:0];
            3'd4: value = render_cycles[62:32];
            3'd5: value = display_wait_cycles[30:0];
            3'd6: value = display_wait_cycles[62:32];
            3'd7: value = expected_checksum[30:0];
            default: value = 31'd0;
        endcase
    end
    assign status = {frame_done_toggle, value};
endmodule
