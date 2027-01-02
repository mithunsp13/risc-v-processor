module top_module(input clk,input rst);

reg [31:0] PC,IF_ID_IR,IF_ID_NPC; //instruction fetch stage
reg [31:0] ID_EX_IR,ID_EX_NPC,ID_EX_A,ID_EX_B,ID_EX_IMM; //instruction decode stage
reg [2:0] ID_EX_type,EX_MEM_type,MEM_WB_type;
reg [31:0] EX_MEM_IR,EX_MEM_B,EX_MEM_ALUout; // execution stage
reg EX_MEM_cond;// required for branch conditions, is high when reg A==0
reg [31:0] MEM_WB_IR,MEM_WB_ALUout,MEM_WB_LMD; //mem stage

reg [31:0] Reg [0:31];
reg [31:0] Mem [0:1023];

integer i;

parameter ADD=6'b000000, SUB=6'b000001, AND=6'b000010, OR=6'b000011, SLT=6'b000100, MUL=6'b000101,
HLT=6'b111111, LW=6'b001000, SW=6'b001001, ADDI=6'b001010, SUBI=6'b001011, SLTI=6'b001100, BNEQZ=6'b001101, BEQZ=6'b001110, NOP = 3'b110;

parameter RR_ALU = 3'b000, RM_ALU = 3'b001, LOAD = 3'b010, STORE = 3'b011, 
BRANCH = 3'b100, HALT = 3'b101;// this will be the type of instruction(assigned to the type values)

reg HALTED; //set after hlt instruction is completed (wb stage)
reg TAKEN_BRANCH; //required to disable instructions after the branch

//register forwarding bit 
wire exmem_writes = (EX_MEM_type == RR_ALU) || (EX_MEM_type == RM_ALU);
wire memwb_writes = (EX_MEM_type == RR_ALU) || (EX_MEM_type == RM_ALU) || (EX_MEM_type == LOAD);

wire [4:0] exmem_rd = (EX_MEM_type == RR_ALU)? EX_MEM_IR[15:11] : EX_MEM_IR[20:16];
wire [4:0] memwb_rd = (EX_MEM_type == RR_ALU)? MEM_WB_IR[15:11] : MEM_WB_IR[20:16];

wire[31:0] memwb_data = (MEM_WB_type == LOAD)? MEM_WB_LMD:MEM_WB_ALUout;

wire [4:0] ex_rs = ID_EX_IR[25:21];
wire [4:0] ex_rt = ID_EX_IR[20:16];

wire [31:0] opA = (exmem_writes && exmem_rd != 0 && exmem_rd == ex_rs) ? EX_MEM_ALUout :(memwb_writes && memwb_rd != 0 && memwb_rd == ex_rs) ? memwb_data :ID_EX_A;
wire [31:0] opB = (exmem_writes && exmem_rd != 0 && exmem_rd == ex_rt) ? EX_MEM_ALUout :(memwb_writes && memwb_rd != 0 && memwb_rd == ex_rt) ? memwb_data :ID_EX_B;                  

always @(posedge clk) begin
    if (rst) begin
        PC <= 0;
        HALTED <= 0;
        IF_ID_IR <= 0;  IF_ID_NPC <= 0;
        ID_EX_type <= NOP;  EX_MEM_type <= NOP;  MEM_WB_type <= NOP;
        for (i = 0; i < 32; i = i + 1) Reg[i] <= 0;
    end
    else if (!HALTED) begin

 //Instruction Fetch Stage

    if(((EX_MEM_IR[31:26]) == BEQZ && (EX_MEM_cond == 1)) || ((EX_MEM_IR[31:26] == BNEQZ) && (EX_MEM_cond == 0))) // condition for jumping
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


//Instruction Decode

    
    ID_EX_A <= (IF_ID_IR[25:21] == 0) ? 32'd0 :(memwb_writes && memwb_rd == IF_ID_IR[25:21]) ? memwb_data :Reg[IF_ID_IR[25:21]];

    ID_EX_A <= (IF_ID_IR[20:16] == 0) ? 32'd0 :(memwb_writes && memwb_rd == IF_ID_IR[20:16]) ? memwb_data :Reg[IF_ID_IR[20:16]];

    ID_EX_NPC <= #2 IF_ID_NPC;
    ID_EX_IR <= #2 IF_ID_IR;
    ID_EX_IMM <= {{16{IF_ID_IR[15]}},{IF_ID_IR[15:0]}};

    case (IF_ID_IR[31:26])
    ADD,SUB,AND,OR,SLT,MUL: ID_EX_type<=#2 RR_ALU;
    ADDI,SUBI,SLTI:         ID_EX_type<=#2 RM_ALU;
    LW:                     ID_EX_type<=#2 LOAD;
    SW:                     ID_EX_type<=#2 STORE;
    BNEQZ,BEQZ:             ID_EX_type<=#2 BRANCH;
    HLT:                    ID_EX_type<=#2 HALT;
    default:                ID_EX_type<=#2 HALT;
    endcase


//Execution stage
    EX_MEM_type <=#2 ID_EX_type;
    EX_MEM_IR <=#2 ID_EX_IR;
    TAKEN_BRANCH <=#2 0;

    case (ID_EX_type)
    RR_ALU: begin
        case (ID_EX_IR[31:26]) // opcode
        ADD: EX_MEM_ALUout<=#2 opA + opB;
        SUB: EX_MEM_ALUout<=#2 opA - opB;
        AND: EX_MEM_ALUout<=#2 opA & opB;
        OR: EX_MEM_ALUout<=#2 opA | opB;
        SLT: EX_MEM_ALUout<=#2 opA < opB;
        MUL: EX_MEM_ALUout<=#2 opA * opB;
        default : EX_MEM_ALUout<=#2 32'hxxxxxxxx;
        endcase
    end
    RM_ALU: begin
        case (ID_EX_IR[31:26])
        ADDI: EX_MEM_ALUout<=#2 opA + ID_EX_IMM;
        SUBI: EX_MEM_ALUout<=#2 opA - ID_EX_IMM;
        SLTI: EX_MEM_ALUout<=#2 opA < ID_EX_IMM;
        default: EX_MEM_ALUout<=#2 32'hxxxxxxxx;
        endcase
    end
    LOAD, STORE:
    begin
        EX_MEM_ALUout<=#2 opA + ID_EX_IMM;// we're calculating the address of the operand to be loaded or stored
        EX_MEM_B<=#2 opB;// forwarded as it'll be required for store instructions later on
    end
    BRANCH: begin
        EX_MEM_ALUout<=#2 ID_EX_NPC + ID_EX_IMM; //we're calculating the target address of the branch
        EX_MEM_cond<=#2 (opA == 0);//these two variables are actually put to use in the IF stage 
    end
    endcase


 //MEM stage

    MEM_WB_type<=#2 EX_MEM_type;
    MEM_WB_IR<=#2 EX_MEM_IR;

    case(EX_MEM_type)
    RR_ALU, RM_ALU: MEM_WB_ALUout <=#2 EX_MEM_ALUout;
    LOAD: MEM_WB_LMD <=#2 Mem[EX_MEM_ALUout];
    STORE: if(TAKEN_BRANCH == 0)//disable write
              Mem[EX_MEM_ALUout] <=#2 EX_MEM_B;
    endcase


//WriteBack stage

    if (TAKEN_BRANCH == 0)
    case (MEM_WB_type)
    RR_ALU: Reg[MEM_WB_IR[15:11]] <=#2 MEM_WB_ALUout;// this is the address of "rd"
    RM_ALU: Reg[MEM_WB_IR[20:16]] <=#2 EX_MEM_ALUout;// this is the address of "rt"
    LOAD: Reg[MEM_WB_IR[20:16]] <=#2 MEM_WB_LMD;//"rt"
    HALT: HALTED<=#2 1'b1;
    endcase

    end
end
endmodule


