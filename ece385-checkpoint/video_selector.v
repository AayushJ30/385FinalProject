// synchronize button levels without debouncing; retain the last exclusive choice.
module video_selector (
    input wire clk, reset, btn1, btn2,
    output reg requested_video
);
    (* ASYNC_REG = "TRUE" *) reg [1:0] buttons_meta, buttons_sync;
    always @(posedge clk) begin
        if (reset) begin
            buttons_meta <= 0;
            buttons_sync <= 0;
            requested_video <= 0;
        end else begin
            buttons_meta <= {btn2, btn1};
            buttons_sync <= buttons_meta;
            case (buttons_sync)
                2'b01: requested_video <= 0;
                2'b10: requested_video <= 1;
                default: requested_video <= requested_video;
            endcase
        end
    end
endmodule
