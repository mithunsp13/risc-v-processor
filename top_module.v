module top_module(input clk1,input clk2)

reg [31:0] PC,IF_ID_IR,IF_ID_NPC; //instruction fetch stage
reg [31:0] ID_EX_IR,ID_EX_NPC,ID_EX_A,ID_EX_B,ID_EX_IMM; //instruction decode stage
reg [2:0] ID_EX_type,EX_MEM_type,MEM_WB_type;
reg [31:0] EX_MEM_IR,EX_MEM_B,EX_MEM_ALUout; // execution stage
reg EX_MEM_cond;// required for branch conditions, is high when reg A==0
reg [31:0] MEM_WB_IR,MEM_WB_ALUout,MEM_WB_LMD; //mem stage

reg [31:0] Reg [0:31];
reg [31:0] Mem [0:1023];

parameter ADD=6'b000000, SUB=6'b000001, AND=6'b000010, OR=6'b000011, SLT=6'b000100, MUL=6'b000101,
HLT=6'b111111, LW=6'b001000, SW=6'b001001, ADDI=6'b001010, SUBI=6'b001011, SLTI=6'b001100, BNEQZ=6'b001101, BEQZ=6'b001110;

parameter RR_ALU = 3'b000, RM_ALU = 3'b001, LOAD = 3'b010, STORE = 3'b011, 
BRANCH = 3'b100, HALT = 3'b101;// this will be the type of instruction(assigned to the type values)

reg HALTED; //set after hlt instruction is completed (wb stage)
reg TAKEN_BRANCH; //required to disable instructions after the branch

always @(posedge clk1) //Instruction Fetch Stage
if (HALTED == 0)
begin
    if(((EX_MEM_IR[31:26]) == BEQZ && (cond == 1)) || ((EX_MEM_IR[31:26] == BNEQZ) && (cond == 1))) // condition for jumping
    begin 
        IF_ID_IR <= #2 Mem[EX_MEM_ALUout];
        TAKEN_BRANCH <= #2 1'b1;
        IF_ID_NPC <= #2 EX_MEM_ALUout+1;
        PC <= #2 EX_MEM_ALUout+1;
    end
    else
    begin 
        IF_ID_IR<=#2 Mem[PC];
        IF_ID_NPC<=#2 PC+1;
        PC<=#2 PC+1;
    end
end

always @(posedge clk2) //Instruction Decode
if (HALTED == 0)
begin
    if(IF_ID_IR [25:21]==5'b00000) ID_EX_A <= 0;
    else 
    ID_EX_A <= #2 Reg[IF_ID_IR[25:21]];

    if(IF_ID_IR[20:16]==5'b00000) ID_EX_B <= 0;
    else
    ID_EX_B <= Reg[IF_ID_IR[20:16]];

    ID_EX_NPC <= #2 IF_ID_NPC;
    ID_EX_IR <= #2 IF_ID_IR;4
    ID_EX_IMM <= {{16{IF_ID_IR[15]}},{IF_ID_IR[15:0]}};

    case (IF_ID_IR[31:26])
    ADD,SUB,AND,OR,SLT,MUL: ID_EX_type<=#2 RR_ALU;
    ADDI,SUBI,SLTI:         ID_EX_type<=#2 RR_ALU;
    LW:                     ID_EX_type<=#2 LOAD;
    SW:                     ID_EX_type<=#2 STORE;
    BNEQZ,BEQZ:             ID_EX_type<=#2 BRANCH;
    HLT:                    ID_EX_type<=#2 HALT;
    default:                ID_EX_type<=#2 HALT;
    endcase
end

always 

always 