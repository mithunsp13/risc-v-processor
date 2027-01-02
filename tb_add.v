`timescale 1ns/1ps
module tb_forwarding;
    reg clk = 0, rst = 1;
    top_module dut(clk, rst);
    always #5 clk = ~clk;

    // opcodes (same as your ISA)
    localparam ADD=6'b000000, SUB=6'b000001, SW=6'b001001,
               ADDI=6'b001010, SUBI=6'b001011, HLT=6'b111111;

    // instruction encoders
    function [31:0] R(input [5:0] op, input [4:0] rs, rt, rd);
        R = {op, rs, rt, rd, 11'd0};
    endfunction
    function [31:0] I(input [5:0] op, input [4:0] rs, rt, input [15:0] imm);
        I = {op, rs, rt, imm};
    endfunction

    integer k, fails = 0;

    task check(input [255:0] name, input [31:0] got, input [31:0] exp);
        begin
            if (got === exp) $display("PASS  %0s = %0d", name, got);
            else begin
                $display("FAIL  %0s: got %0d, expected %0d", name, got, exp);
                fails = fails + 1;
            end
        end
    endtask

    initial begin
        for (k = 0; k < 1024; k = k + 1) dut.Mem[k] = 0;

        // ---- Test 1: distance 1, both operands (EX/MEM forward) ----
        dut.Mem[0]  = I(ADDI, 0, 1, 5);          // ADDI R1,R0,5
        dut.Mem[1]  = R(ADD, 1, 1, 2);           // ADD  R2,R1,R1      -> 10

        // ---- Test 2: priority, newest producer wins ----
        dut.Mem[2]  = I(ADDI, 0, 3, 7);          // ADDI R3,R0,7
        dut.Mem[3]  = I(ADDI, 0, 3, 9);          // ADDI R3,R0,9
        dut.Mem[4]  = R(ADD, 3, 3, 4);           // ADD  R4,R3,R3      -> 18

        // ---- Test 3: distance 2 (MEM/WB forward) ----
        dut.Mem[5]  = I(ADDI, 0, 5, 3);          // ADDI R5,R0,3
        dut.Mem[6]  = I(ADDI, 0, 6, 4);          // filler
        dut.Mem[7]  = R(ADD, 5, 5, 7);           // ADD  R7,R5,R5      -> 6

        // ---- Test 4: distance 3 (register-file bypass in ID) ----
        dut.Mem[8]  = I(ADDI, 0, 8, 2);          // ADDI R8,R0,2
        dut.Mem[9]  = I(ADDI, 0, 21, 0);         // filler
        dut.Mem[10] = I(ADDI, 0, 22, 0);         // filler
        dut.Mem[11] = R(ADD, 8, 8, 9);           // ADD  R9,R8,R8      -> 4

        // ---- Test 5: store data forwarding ----
        dut.Mem[12] = I(ADDI, 0, 10, 9);         // ADDI R10,R0,9
        dut.Mem[13] = I(SW, 0, 10, 100);         // SW   R10,100(R0)   -> Mem[100]=9

        // ---- Test 6: address (base register) forwarding ----
        dut.Mem[14] = I(ADDI, 0, 11, 50);        // ADDI R11,R0,50
        dut.Mem[15] = I(SW, 11, 4, 0);           // SW   R4,0(R11)     -> Mem[50]=18

        // ---- Test 7: R0 must never be forwarded ----
        dut.Mem[16] = I(ADDI, 0, 0, 5);          // ADDI R0,R0,5
        dut.Mem[17] = R(ADD, 0, 0, 14);          // ADD  R14,R0,R0     -> 0

        // ---- Test 8: back-to-back dependent chain ----
        dut.Mem[18] = I(ADDI, 0, 16, 1);         // R16 = 1
        dut.Mem[19] = R(ADD, 16, 16, 16);        // 2
        dut.Mem[20] = R(ADD, 16, 16, 16);        // 4
        dut.Mem[21] = R(ADD, 16, 16, 16);        // 8                  -> R16=8

        // ---- Test 9: operand A vs B (catches rs/rt mix-ups) ----
        dut.Mem[22] = I(ADDI, 0, 18, 10);        // ADDI R18,R0,10  (A is dist 2)
        dut.Mem[23] = I(ADDI, 0, 19, 3);         // ADDI R19,R0,3   (B is dist 1)
        dut.Mem[24] = R(SUB, 18, 19, 23);        // SUB  R23,R18,R19   -> 7

        // ---- Test 10: SUBI with forwarded A ----
        dut.Mem[25] = I(ADDI, 0, 24, 20);        // ADDI R24,R0,20
        dut.Mem[26] = I(SUBI, 24, 25, 8);        // SUBI R25,R24,8     -> 12

        dut.Mem[27] = {HLT, 26'd0};              // HLT (keep it last)

        // release reset
        #22 rst = 0;

        // wait for HLT with a timeout
        fork : run
            begin wait (dut.HALTED); disable run; end
            begin #5000 $display("TIMEOUT: HALTED never set"); $finish; end
        join
        #20;

        $display("---- results ----");
        check("T1  R2  (dist 1)",        dut.Reg[2],  10);
        check("T2  R4  (priority)",      dut.Reg[4],  18);
        check("T3  R7  (dist 2)",        dut.Reg[7],  6);
        check("T4  R9  (dist 3 bypass)", dut.Reg[9],  4);
        check("T5  Mem[100] (store)",    dut.Mem[100], 9);
        check("T6  Mem[50] (address)",   dut.Mem[50], 18);
        check("T7  R14 (R0 guard)",      dut.Reg[14], 0);
        check("T8  R16 (chain)",         dut.Reg[16], 8);
        check("T9  R23 (A vs B)",        dut.Reg[23], 7);
        check("T10 R25 (SUBI fwd)",      dut.Reg[25], 12);

        if (fails == 0) $display("ALL TESTS PASSED");
        else            $display("%0d TEST(S) FAILED", fails);
        $finish;
    end

    initial begin
        $dumpfile("fwd.vcd");
        $dumpvars(0, tb_forwarding);
    end
endmodule