// functional model for the legacy 8-bit framebuffer's icarus regression only.
// do not add this file to vivado; xsim uses the actual xilinx xpm library.
module xpm_memory_sdpram #(
    parameter ADDR_WIDTH_A=17, ADDR_WIDTH_B=17, AUTO_SLEEP_TIME=0,
    BYTE_WRITE_WIDTH_A=8, CASCADE_HEIGHT=0, CLOCKING_MODE="independent_clock",
    ECC_MODE="no_ecc", MEMORY_OPTIMIZATION="true", MEMORY_PRIMITIVE="block",
    MEMORY_SIZE=614400, MESSAGE_CONTROL=0, READ_DATA_WIDTH_B=8,
    READ_LATENCY_B=1, READ_RESET_VALUE_B="0", RST_MODE_B="SYNC",
    SIM_ASSERT_CHK=0, USE_EMBEDDED_CONSTRAINT=0, WAKEUP_TIME="disable_sleep",
    WRITE_DATA_WIDTH_A=8, WRITE_MODE_B="read_first", WRITE_PROTECT=1
) (
    input wire clka, ena, wea,
    input wire [ADDR_WIDTH_A-1:0] addra,
    input wire [WRITE_DATA_WIDTH_A-1:0] dina,
    input wire clkb, enb, regceb,
    input wire [ADDR_WIDTH_B-1:0] addrb,
    output logic [READ_DATA_WIDTH_B-1:0] doutb,
    input wire rstb, sleep, injectsbiterra, injectdbiterra,
    output wire sbiterrb, dbiterrb
);
    logic [7:0] memory [0:MEMORY_SIZE/8-1];
    assign sbiterrb = 0;
    assign dbiterrb = 0;
    initial begin
        if (WRITE_DATA_WIDTH_A != 8 || READ_DATA_WIDTH_B != 8 ||
            READ_LATENCY_B != 1 || BYTE_WRITE_WIDTH_A != 8)
            $fatal(1, "unsupported configuration in test-only xpm model");
    end
    always @(posedge clka)
        if (ena && wea && !sleep) memory[addra] <= dina;
    always @(posedge clkb)
        if (rstb) doutb <= 0;
        else if (enb && !sleep) doutb <= memory[addrb];
endmodule
