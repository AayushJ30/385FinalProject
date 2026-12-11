module axi_scene_reader #(
    parameter integer TIMEOUT_CYCLES = 1000000
) (
    input logic clk, reset,
    input logic request_valid,
    output logic request_ready,
    input logic [31:0] request_addr,
    output logic record_valid,
    input logic record_ready,
    output logic [127:0] record_data,
    output logic error,
    output logic [31:0] m_axi_araddr,
    output logic [7:0] m_axi_arlen,
    output logic [2:0] m_axi_arsize,
    output logic [1:0] m_axi_arburst,
    output logic m_axi_arlock,
    output logic [3:0] m_axi_arcache,
    output logic [2:0] m_axi_arprot,
    output logic [3:0] m_axi_arqos,
    output logic m_axi_arvalid,
    input logic m_axi_arready,
    input logic [31:0] m_axi_rdata,
    input logic [1:0] m_axi_rresp,
    input logic m_axi_rlast, m_axi_rvalid,
    output logic m_axi_rready
);

    // aligned 4 beat transaction and a record holding register.
    // aligned to prevent burst from crossing an axi 4 kib boundary.
    typedef enum logic [2:0] {IDLE, ADDRESS, DATA, HOLD, FAILED} State;
    State state;
    logic [1:0] beat;
    logic [31:0] timeout_count;
    assign request_ready = state == IDLE;
    assign m_axi_arvalid = state == ADDRESS;
    assign m_axi_rready = state == DATA;
    assign m_axi_arlen = 8'd3;
    assign m_axi_arsize = 3'd2;
    assign m_axi_arburst = 2'b01;
    assign m_axi_arlock = 0;
    // normal non-cacheable memory, modifiable so width converters may pack beats.
    assign m_axi_arcache = 4'b0011;
    assign m_axi_arprot = 0;
    assign m_axi_arqos = 0;
    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            record_valid <= 0;
            record_data <= 0;
            error <= 0;
            beat <= 0;
            timeout_count <= 0;
            m_axi_araddr <= 0;
        end else begin
            if (state == ADDRESS || state == DATA) timeout_count <= timeout_count + 1;
            else timeout_count <= 0;
            case (state)
                IDLE: if (request_valid) begin
                    if (request_addr[3:0] != 0) begin
                        error <= 1;
                        state <= FAILED;
                        
                    end else begin
                        m_axi_araddr <= request_addr;
                        beat <= 0;
                        state <= ADDRESS;
                    end
                end
                ADDRESS: if (m_axi_arready) begin
                    timeout_count <= 0;
                    state <= DATA;

                end
                DATA: if (m_axi_rvalid) begin
                    timeout_count <= 0;
                    if (m_axi_rresp != 0 || m_axi_rlast != (beat == 3)) begin
                        error <= 1;
                        state <= FAILED;

                    end else begin
                        record_data[32*beat +: 32] <= m_axi_rdata;
                        if (beat == 3) begin
                            record_valid <= 1;
                            state <= HOLD;
                            
                        end else beat <= beat + 1'b1;
                    end
                end
                HOLD: if (record_ready) begin
                    record_valid <= 0;
                    state <= IDLE;


                end
                default: state <= FAILED;
            endcase
            if ((state == ADDRESS || state == DATA) && timeout_count == TIMEOUT_CYCLES-1) begin
                error <= 1;
                record_valid <= 0;
                state <= FAILED;

            end
        end
    end
endmodule
