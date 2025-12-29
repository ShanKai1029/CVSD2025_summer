module core #( // DO NOT MODIFY INTERFACE!!!
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 32
) ( 
    input i_clk,
    input i_rst_n,

    // Testbench IOs
    output [2:0] o_status, 
    output       o_status_valid,

    // Memory IOs
    output [ADDR_WIDTH-1:0] o_addr,
    output [DATA_WIDTH-1:0] o_wdata,
    output                  o_we,
    input  [DATA_WIDTH-1:0] i_rdata
);

// ---------------------------------------------------------------------------
// Wires and Registers
// ---------------------------------------------------------------------------
// ---- Add your own wires and registers here if needed ---- //
reg signed [DATA_WIDTH-1:0] x [0:31];
reg signed [DATA_WIDTH-1:0] fp [0:31];

reg [ADDR_WIDTH-1:0] addr;
reg                  write_en;
reg [DATA_WIDTH-1:0] write_data;
wire [DATA_WIDTH-1:0] read_data;

reg delay;
reg delay_IF;

reg [2:0] status;
reg out_status_valid;

assign o_addr = addr;
assign o_we = write_en;
assign o_wdata = write_data;
assign o_status = status;
assign o_status_valid = out_status_valid;
assign read_data = i_rdata; //read data save memory data

reg [ADDR_WIDTH-1:0] PC;

integer i, j, k;
// ---------------------------------------------------------------------------
// Continuous Assignment
// ---------------------------------------------------------------------------
// ---- Add your own wire data assignments here if needed ---- //


parameter IDLE = 3'd0, IF = 3'd1, ID = 3'd2, EXEC = 3'd3, WB = 3'd4, NEXT_PC = 3'd5, Process_END = 3'd6;
// state control
reg [2:0] state;
reg [2:0] state_next;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        state <= 0;
    end else begin
        state <= state_next;
    end
end

always @* begin
    state_next = IDLE;
    case (state)
        IDLE: begin
            state_next = IF;
        end
        IF: begin
            // state_next = ID;
            if(delay_IF) begin
                state_next = IF;
            end else begin
                state_next = ID;
            end
        end
        ID: begin
            state_next = EXEC;
        end
        EXEC: begin
            state_next = WB;
        end
        WB: begin
            if(delay) state_next = WB;
            else state_next = NEXT_PC;
        end
        NEXT_PC: begin
            if(status == `EOF_TYPE) state_next = Process_END;
            else state_next=IF;
        end
        Process_END: begin
            state_next = IDLE;
        end
        default: begin
            state_next = state;
        end
    endcase
end

always@*begin
    if(state == WB) begin
        if(!delay) out_status_valid=1;
        else out_status_valid=0;
    end
    else begin
        out_status_valid=0;
    end
end

always @(*) begin
    write_en = 0;
    if(state == WB) begin
        if(status == `S_TYPE) begin
            write_en = 1;
        end 
        // else write_en=0;
    end
    // else begin
    //     write_en=0;
    // end
end

reg [4:0] r1;
reg [4:0] r2;
reg [4:0] rd;
reg [2:0] funct3;
reg [6:0] funct7;
//opcode
reg [6:0] opcode;

reg [4:0] r1_next;
reg [4:0] r2_next;
reg [4:0] rd_next;
reg [2:0] funct3_next;
reg [6:0] funct7_next;
reg [6:0] opcode_next;

always @* begin
    if (state == IF) begin
        r1_next     = read_data[19:15];
        r2_next     = read_data[24:20];
        rd_next     = read_data[11:7];
        funct3_next = read_data[14:12];
        funct7_next = read_data[31:25];
        opcode_next = read_data[6:0];
    end
    else begin
        r1_next = r1;
        r2_next = r2;
        rd_next = rd;
        funct3_next = funct3;
        funct7_next = funct7;
        opcode_next = opcode;
    end
end
always @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        r1 <= 0;
        r2 <= 0;
        rd <= 0;
        funct3 <= 0;
        funct7 <= 0;
        opcode <= 0;
    end else begin
        r1 <= r1_next;
        r2 <= r2_next;
        rd <= rd_next;
        funct3 <= funct3_next;
        funct7 <= funct7_next;
        opcode <= opcode_next;
    end
end

//delay for LW
always@(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        delay<=0;
    end
    else begin
        if(state == EXEC) begin
            if(status == `I_TYPE) begin
                if(opcode == `OP_LW || opcode == `OP_FLW) begin
                    delay<=1;
                end
            end
        end
        else if (state == WB) begin
            delay <= 0;
        end
        else delay <= delay;
    end
end

always@(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        delay_IF <= 1;
    end
    else begin
        if(state == IF) begin
            delay_IF <= 0;
        end else begin
            delay_IF <= 1;
        end
    end
end

//============================process begin========================================


reg signed [31:0] op1;
reg signed [31:0] op2;
reg signed [32:0] opd;
reg signed [32:0] opd_PC;


//1. IF
//PC
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        PC <= 0;
    end else begin
        if(state == NEXT_PC) begin
            if(opcode == `OP_JALR) begin
                PC <= (opd_PC) & (~1); //r1 + immde[31:20]
            end
            else if(opcode == 7'b1100011) begin
                if(funct3 == `FUNCT3_BEQ) begin
                    if(op1 == op2) PC <= opd_PC;
                    else PC <= PC + 32'h00000004;
                end
                else begin // BLT
                    if(status == `B_TYPE) begin
                        if(op1 < op2) begin
                            PC <= opd_PC;
                        end
                        else PC <= PC+32'h00000004;
                    end
                    else begin
                        PC <= PC+32'h00000004;
                    end
                end
            end
            else begin
                PC <= PC+32'h00000004;
            end
        end 
        else begin
            PC <= PC;
        end
    end
end

reg[31:0] cnt;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        cnt <= 1;
    end
    else begin
        if(state == NEXT_PC) cnt<=cnt+1;
    end
end

//addr_control
// always@(posedge i_clk or negedge i_rst_n) begin
//     if(!i_rst_n) begin
//         addr <= 0;
//     end
//     else begin
//         if(state_next == IF) begin
//             addr <= PC;
//         end
//         else if(state_next == WB) begin
//             if(opcode == `OP_LW || opcode == `OP_SW || opcode == `OP_FLW || opcode == `OP_FSW) addr <= opd;
//             else addr <= PC;
//         end
//         else addr <= PC;
//     end
// end

always@* begin
    if(state == IF) begin
        addr=PC;
    end
    else if(state == WB) begin
        if(opcode == `OP_LW || opcode == `OP_SW || opcode == `OP_FLW || opcode == `OP_FSW) addr=opd;
        else addr=PC;
    end
    else addr=PC;
end

//2. ID
//3. EXEC

//check fp number
function is_zero; 
    input [31:0] op;
    begin
        if(op[30:23] == 8'd0) begin   // exp = 0
            if(op[22:0] == 23'd0) begin   // mantissa = 0
                is_zero=1;
            end
            else begin                 // mantissa != 0
                //subnormal number
                is_zero=0;
            end
        end
        else is_zero=0;
    end
endfunction

function is_invalid;
    input [31:0] op;
    begin
        if(op[30:23] == 8'd255) begin   // exp = 255
            // mantissa = 0 => Signaling NaN, Quiet NAN, mantissa != 0 => Positive infinite, Negative infinite
            is_invalid=1;
        end
        else begin     
            is_invalid=0;
        end
    end
endfunction

function is_subnormal;
    input [31:0] op;
    begin
        if(op[30:23] == 8'd0) begin   // exp = 0
            if(op[22:0] == 23'd0) begin   // mantissa = 0
                is_subnormal=0;
            end
            else begin                 // mantissa != 0
                is_subnormal=1;
            end
        end
        else begin          
            is_subnormal=0;
        end
    end
endfunction

reg [4:0] max;
function [4:0] leading_zero;
    input [26:0]fraction; //1'b1 + 23bit mantiss
begin
    max = 0;
    for(i=26; i>=0; i=i-1) begin
        if(fraction[i] == 1) begin
            if(i > max) max = i;
            else max = max;
        end
    end
    if(max == 0) begin
        if(fraction[0] == 1) leading_zero = 26;
        else leading_zero = 27;
    end
    else leading_zero = 27 - max - 1;
end
endfunction

reg [5:0] max_mul; 
function [4:0] mul_leading_zero;
    input [47:0]fraction; //1'b1 + 23bit mantiss
    // xx.{46'bm}
begin
    max_mul = 0;
    for(i=47; i>=0; i=i-1) begin
        if(fraction[i] == 1) begin
            if(i > max_mul) max_mul = i;
            else max_mul = max_mul;
        end
    end
    if(max_mul == 0) begin
        if(fraction[0] == 1) mul_leading_zero = 47;
        else mul_leading_zero = 48;
    end
    else mul_leading_zero = 48 - max_mul - 1;
end
endfunction

wire s1 = op1[31];
wire [7:0] exp1 = op1[30:23];
wire [22:0] mant1 = op1[22:0];

wire s2 = op2[31];
wire [7:0] exp2 = op2[30:23];
wire [22:0] mant2 = op2[22:0];



//always block specially for FMUL
reg [7:0]  exp1_mul;
reg [7:0]  exp2_mul;
reg [47:0] mant_mul_result;
reg [47:0] mant_mul_result_shift;
reg [25:0] mant_mul_result_normal;
reg [24:0] mant_mul_result_rounded;
reg [22:0] mant_mul_result_final;
reg [23:0] mant1_mul; // one more bit for 1.m or 0.m
reg [23:0] mant2_mul;
reg [7:0] mul_exp_result; // one more bit
reg [7:0] mul_exp_result_normal;
reg [7:0] mul_exp_final_result;
reg mul_s_result;
reg [31:0] mul_fp_result;
// reg sticky_mul;
always@* begin
    exp1_mul=0;
    exp2_mul=0;
    mant_mul_result=0;
    mant_mul_result_shift=0;
    mant_mul_result_normal=0;
    mant_mul_result_rounded=0;
    mant_mul_result_final=0;
    mant1_mul=0;
    mant2_mul=0;
    mul_exp_result=0;
    mul_s_result=0;
    mul_fp_result=0;
    mul_exp_result_normal = 0;
    mul_exp_final_result = 0;
    if(opcode == 7'b1010011) begin
        if(status==`R_TYPE) begin
            if(funct7 == `FUNCT7_FMUL) begin  //FSUB
                //op1 is subnormal => "2^-126" * 0.m => exp = 00000001
                if(is_subnormal(op1)) begin
                    mant1_mul = {1'b0, mant1};
                    exp1_mul = 8'b1;
                end
                else begin
                    mant1_mul = {1'b1, mant1};
                    exp1_mul = exp1;
                end
                //op2 subnormal??
                if(is_subnormal(op2)) begin
                    mant2_mul = {1'b0, mant2};
                    exp2_mul = 8'b1;
                end
                else begin
                    mant2_mul = {1'b1, mant2};
                    exp2_mul = exp2;
                end
                
                if(is_zero(op1) || is_zero(op2)) begin
                    mul_fp_result = 0;
                end
                else begin // op1, op2 are normal numbers
                    if(s1 == s2) mul_s_result = 1'b0;
                    else mul_s_result = 1'b1;
                    
                    mul_exp_result = exp1_mul + exp2_mul - 127;

                    mant_mul_result = mant1_mul * mant2_mul;

                    //Normalize
                    if(mul_leading_zero(mant_mul_result) == 0) begin //{2'b11}.m
                        mul_exp_result_normal=mul_exp_result+1;
                        mant_mul_result_shift = 0;
                        mant_mul_result_normal = mant_mul_result[47:22]; // two more R,S bits
                        if(mant_mul_result[22:0] != 0) mant_mul_result_normal[0] = 1;
                        else mant_mul_result_normal[0] = 0;
                    end
                    else begin
                        mul_exp_result_normal = mul_exp_result - mul_leading_zero(mant_mul_result) + 1;
                        mant_mul_result_shift = mant_mul_result << mul_leading_zero(mant_mul_result);
                        mant_mul_result_normal = mant_mul_result_shift[47:22];
                        if(mant_mul_result_shift[22:0] != 0) mant_mul_result_normal[0] = 1;
                        else mant_mul_result_normal[0] = 0;
                    end
                    // if(mant_mul_result[47]) begin
                    //     mul_exp_result=mul_exp_result+1;
                    //     mant_mul_result_normal = mant_mul_result[47:23]; // two more R,S bits
                    //     if(mant_mul_result[23:0] != 0) mant_mul_result_normal[0] = 1;
                    //     else mant_mul_result_normal[0] = 0;
                    // end
                    // else begin
                    //     mant_mul_result_normal = mant_mul_result[46:22]; //25bit
                    //     //sticky decide
                    //     if(mant_mul_result[22:0] != 0) begin 
                    //         mant_mul_result_normal[0] = 1;
                    //     end
                    //     else begin
                    //         mant_mul_result_normal[0] = 0;
                    //     end
                    // end

                    //rounding 
                    
                    // mant_mul_result_rounded = {2'b01, mant_mul_result_normal[24:2]};
                   
                    if(mant_mul_result_normal[1:0] == 2'b11) begin
                        mant_mul_result_rounded={2'b01, mant_mul_result_normal[24:2]} + 1'b1;
                    end
                    else if(mant_mul_result_normal[2:0] == 3'b110) begin
                        mant_mul_result_rounded={2'b01, mant_mul_result_normal[24:2]} + 1'b1;
                    end
                    else mant_mul_result_rounded = {2'b01, mant_mul_result_normal[24:2]};

                    //normalized for rounded
                    if(mant_mul_result_rounded[24]) begin
                        mul_exp_final_result = mul_exp_result_normal + 1;
                        mant_mul_result_final = mant_mul_result_rounded[23:1];
                    end
                    else begin
                        mul_exp_final_result = mul_exp_result_normal;
                        mant_mul_result_final = mant_mul_result_rounded[22:0];
                    end
                    
                    mul_fp_result = {mul_s_result, mul_exp_final_result, mant_mul_result_final};
                end
            end
            else begin
                
            end
        end
    end
end

//block for FCVTWS
reg signed [7:0] real_exp;
reg [24:0] signature; //01.m
reg signed [55:0] signature_ext; //{33bit int, 23 bit signature}
reg signed [55:0] signature_ext_shifted;
reg signed [33:0] signature_ext_sticky; //34bit
reg FCVTWS_s;
reg signed [31:0] FCVTWS_result;

always@* begin
    signature = {2'b01, mant1};
    FCVTWS_s = s1;
    FCVTWS_result = 0;
    signature_ext = 0;
    signature_ext_shifted = 0;
    signature_ext_sticky = 0;
    real_exp = 0;
    if(opcode == 7'b1010011) begin
        if(status==`R_TYPE) begin
            if(funct7 == `FUNCT7_FCVTWS) begin  //FCVTWS
                //op1 is subnormal?
                if(is_subnormal(op1)) FCVTWS_result = 0;
                else begin
                    real_exp = exp1 - 127; // shift amount

                    signature_ext = {32'b0, 1'b1, mant1}; // 000...0001.m
                    if(FCVTWS_s) signature_ext = -$signed(signature);
                    else signature_ext = $signed(signature);

                    if(real_exp >= 0) begin
                        signature_ext_shifted = signature_ext << real_exp + 1;
                        signature_ext_sticky[33:1] = signature_ext_shifted[55:23];
                        if(signature_ext_shifted[21:0] != 0) signature_ext_sticky[0] = 1'b1;
                        else signature_ext_sticky[0] = 1'b0;
                        
                        if(signature_ext_sticky[1:0] == 2'b11) begin
                            FCVTWS_result = signature_ext_sticky[33:2] + 1;
                        end
                        else if(signature_ext_sticky[1:0] == 2'b10) begin
                            if(FCVTWS_s) begin
                                if(signature_ext_sticky[2] == 1'b0) FCVTWS_result = signature_ext_sticky[33:2] + 1;
                                else FCVTWS_result = signature_ext_sticky[33:2];
                            end
                            else begin
                                if(signature_ext_sticky[2] == 1'b1) FCVTWS_result = signature_ext_sticky[33:2] + 1;
                                else FCVTWS_result = signature_ext_sticky[33:2];
                            end
                            
                        end
                        else FCVTWS_result = signature_ext_sticky[33:2];
                    end
                    else if(real_exp == -1) begin // 000...0000.1(m-1)
                        if(mant1 != 0) FCVTWS_result = 32'b1;
                        else FCVTWS_result = 32'b0;
                    end
                    else begin //000...0000.01(m-2) //if(real_exp < -1)
                        FCVTWS_result = 32'b0;
                    end
                end
            end
            else begin
                // FCVTWS_result = 0;
            end
        end
        else begin
            // FCVTWS_result = 0;
        end
    end
end

//always block specially for FSUB

// reg [22:0] man_result;
reg s_result;
reg [7:0] exp_result;
reg [7:0] shift_amount;

reg [25:0] larger_sig;
reg [25:0] shift_sig;
reg [25:0] slide_shift;
reg [26:0] sig_sub;
reg [25:0] sig_normalized_1st; // 26 bit
reg [7:0] exp_normalized_1st;
reg [24:0] sig_rounded;
reg [23:0] sig_normalized_2nd; //24bit
reg [7:0] exp_normalized_2nd;

reg [31:0] fp_result;

//extend bits for rounding
reg [25:0] sig1_ext; // 1 (implicit) . 23 (mant) + 2 (G, R bits)
reg [25:0] sig2_ext;
reg [7:0] exp1_sub;
reg [7:0] exp2_sub;
wire op_is_add = (s1 != s2);

always @* begin
    s_result=0;
    exp_result=0;
    // man_result=0;
    exp_normalized_1st=0;
    fp_result = 0;
    shift_amount = 0;
    larger_sig = 0;
    shift_sig = 0;
    slide_shift = 0;
    sig_sub = 0;
    sig_normalized_1st = 0;
    sig_rounded = 0;
    sig_normalized_2nd = 0;
    exp_normalized_2nd = 0;
    if(opcode == 7'b1010011) begin
        if(status==`R_TYPE) begin
            if(funct7 == `FUNCT7_FSUB) begin  //FSUB
                //op1 is subnormal?
                if(is_subnormal(op1)) begin 
                    sig1_ext = {1'b0, mant1, 2'b00};
                    exp1_sub = 8'b1;
                end
                else begin 
                    sig1_ext = {1'b1, mant1, 2'b00};
                    exp1_sub = exp1;
                end
                //op2 subnormal??
                if(is_subnormal(op2)) begin 
                    sig2_ext = {1'b0, mant2, 2'b00};
                    exp2_sub = 8'b1;
                end
                else begin 
                    sig2_ext = {1'b1, mant2, 2'b00};
                    exp2_sub = exp2;
                end

                //Shift smaller number right
                if (exp1_sub > exp2_sub) begin
                    larger_sig = sig1_ext;
                    s_result = s1;
                    exp_result = exp1_sub;
                    shift_amount = exp1_sub - exp2_sub;
                    shift_sig = sig2_ext >> shift_amount;
                    slide_shift = {shift_sig[25:1], 1'b0} << shift_amount;
                    if((sig2_ext - slide_shift) != 0) shift_sig[0] = 1;
                    else shift_sig[0] = 0;
                    // if(sig2_ext[shift_amount-1:0] != 0) shift_sig[0] = 1;
                    // else shift_sig[0] = 0;
                end else if(exp1_sub < exp2_sub) begin
                    larger_sig = sig2_ext;
                    s_result = ~s1;
                    exp_result = exp2_sub;
                    shift_amount = exp2_sub - exp1_sub;
                    shift_sig = sig1_ext >> shift_amount;
                    slide_shift = {shift_sig[25:1], 1'b0} << shift_amount;
                    if((sig1_ext - slide_shift) != 0) shift_sig[0] = 1;
                    else shift_sig[0] = 0;
                    // if(sig1_ext[shift_amount-1:0] != 0) shift_sig[0] = 1;
                    // else shift_sig[0] = 0;
                end else begin //exp1 == exp2
                    if(sig1_ext > sig2_ext) begin
                        larger_sig = sig1_ext;
                        s_result = s1;
                        exp_result = exp1_sub;
                        shift_amount = 0;
                        shift_sig = sig2_ext;
                        slide_shift = 0;
                    end else if (sig1_ext < sig2_ext) begin
                        larger_sig = sig2_ext;
                        s_result = ~s1;
                        exp_result = exp2_sub;
                        shift_amount = 0;
                        shift_sig = sig1_ext;
                        slide_shift = 0;
                    end else begin
                        larger_sig = sig1_ext;
                        s_result = s1;
                        exp_result = exp1_sub;
                        shift_amount = 0;
                        shift_sig = sig2_ext;
                        slide_shift = 0;
                    end
                end

                if(op_is_add) begin
                    sig_sub = larger_sig + shift_sig;
                    if(sig_sub[26]) begin 
                        exp_normalized_1st = exp_result+1;
                        sig_normalized_1st = sig_sub[26:1];
                        if(sig_sub[1:0] != 0) sig_normalized_1st[0] = 1;
                        else sig_normalized_1st[0] = 0;
                    end
                    else begin
                        exp_normalized_1st = exp_result;
                        sig_normalized_1st = sig_sub[25:0];
                    end
                end
                else begin
                    sig_sub = larger_sig - shift_sig;
                        
                    exp_normalized_1st = exp_result - (leading_zero(sig_sub)-1); //01.m => 00.1m actully only shift 1 bit
                    sig_normalized_1st = sig_sub << (leading_zero(sig_sub)-1); //1.m                               
                end

                //rounding
                // sig_normalized_1st: 26bit => {"1'b1, 23bits", R, S}
                if(sig_normalized_1st[1:0] == 2'b11) begin   // sig_rounded: {2'b01, mant}
                    sig_rounded = {1'b0, sig_normalized_1st[25:2]} + 1;
                end
                else if(sig_normalized_1st[2:0] == 3'b110) begin
                    sig_rounded = {1'b0, sig_normalized_1st[25:2]} + 1;
                end
                else sig_rounded = {1'b0, sig_normalized_1st[25:2]};
                
                //one more normalize
                if(sig_rounded[24]) begin
                    exp_normalized_2nd = exp_normalized_1st + 1;
                    sig_normalized_2nd = sig_rounded[24:1];
                end else begin
                    exp_normalized_2nd = exp_normalized_1st;
                    sig_normalized_2nd = sig_rounded[23:0];
                end

                fp_result = {s_result, exp_normalized_2nd, sig_normalized_2nd[22:0]};
                if(fp_result[30:0] == 31'b0) fp_result = 32'b0;
            end
            else begin 
                // fp_result = 0;
            end
        end
        else begin  // `INVALID_TYPE
            // fp_result = 0;
        end
    end
end

//ALU for PC
reg signed [32:0] alu_PC_result;
always @* begin
    if(state == IDLE) begin
        alu_PC_result = 0;
    end else if (state == ID) begin
        alu_PC_result = 0;
    end else if(state == EXEC) begin
        case (opcode)
            7'b1100011: begin // `OP_BEQ, `OP_BLT
                alu_PC_result = $signed(PC) + ($signed({read_data[31],read_data[7],read_data[30:25],read_data[11:8]})<<1);
            end
            7'b1100111: begin // `OP_JALR
                alu_PC_result = op1 + op2;
            end
            default: begin
                alu_PC_result = 0;
            end
        endcase
    end else begin
        alu_PC_result = 0;
    end
end

reg signed [32:0] alu_result;
//ALU for Register
always @* begin
    if(state == IDLE) begin
        alu_result = 0;
    end else if(state == IF) begin
        alu_result = 0;
    end else if(state == EXEC) begin
        case (opcode)
            7'b0110011: begin //`OP_SUB, `OP_SLT, `OP_SRL
                if(funct7 == 7'b0000000) begin //OP_SLT, OP_SRL
                    if(funct3 == 3'b010) begin // `FUNCT3_SLT
                        if(op1 < op2) alu_result = 1;
                        else alu_result = 0; 
                    end
                    else begin //SRL
                        alu_result = $unsigned(op1) >> op2;                 
                    end
                end
                else begin //OP_SUB
                    alu_result = op1 - op2;             
                end
            end
            7'b0010011: begin // `OP_ADDI
                alu_result = op1 + op2;
            end
            7'b0000011: begin // `OP_LW
                alu_result = op1 + op2;
            end
            7'b0100011: begin // `OP_SW
                alu_result = op1 + op2;
            end
            7'b1100011: begin // `OP_BEQ, `OP_BLT
                alu_result = $signed(PC) + ($signed({read_data[31],read_data[7],read_data[30:25],read_data[11:8]})<<1);
            end
            7'b1100111: begin // `OP_JALR
                alu_result = PC + 32'h00000004;
            end
            7'b0010111: begin // `OP_AUIPC
                alu_result = op1 + op2;
            end
            7'b1010011: begin //OP_FSUB, OP_FMUL, OP_FCVTWS, OP_FCLASS
                if(funct7 == `FUNCT7_FSUB) begin   // OP_FSUB
                    alu_result = fp_result;
                end
                else if(funct7 == 7'b0001000) begin  // OP_FMUL
                    alu_result = mul_fp_result;
                end
                else if(funct7 == 7'b1100000) begin   // OP_FCVTWS
                    if(op1[30:23] >= 158) begin
                        alu_result = 0;
                    end else begin
                        alu_result = FCVTWS_result;
                    end
                end
                else begin    // OP_FCLASS
                    if(op1[30:23] == 8'd0) begin   // exp = 0
                        if(op1[22:0] == 23'd0) begin   // mantissa = 0
                            if(op1[31] == 1'b0) alu_result = 33'h0_0000_0010;  // Positive zero
                            else alu_result = 33'h0_0000_0008;                 // Negative zero
                        end
                        else begin                 // mantissa != 0
                            if(op1[31] == 1'b0) alu_result = 33'h0_0000_0020;  // Positive subnormal number
                            else alu_result = 33'h0_0000_0004;                 // Negative subnormal number
                        end
                    end
                    else if(op1[30:23] == 8'd255) begin   // exp = 255
                        if(op1[22:0] == 23'd0) begin     // mantissa = 0
                            if(op1[31] == 1'b0) alu_result = 33'h0_0000_0080;  // Positive infinite
                            else alu_result = 33'h0_0000_0001;                 // Negative infinite
                        end
                        else begin                       // mantissa != 0
                            if(op1[22] == 0) alu_result = 33'h0_0000_0100;     // Signaling NaN
                            else alu_result = 33'h0_0000_0200;                 // Quiet NAN
                        end
                    end
                    else begin          // 0 < exp < 255
                        if(op1[31] == 1'b0) alu_result = 33'h0_0000_0040;  // Positive normal number
                        else alu_result = 33'h0_0000_0002;                 // Negative normal number
                    end
                end
            end
            7'b0000111: begin // OP_FLW
                alu_result = op1 + op2;
            end
            7'b0100111: begin //OP_FSW
                alu_result = op1 + op2;         
            end
            7'b1110011: begin //OP_EOF
                alu_result = 0;
            end
            default: begin
                alu_result = 0;
            end
        endcase
    end else begin
        alu_result = 0;
    end
end

//assign op1, op2
always @ (posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        op1 <= 0;
        op2 <= 0;
    end else begin
        if(state == IDLE) begin
            op1 <= 0;
            op2 <= 0;
        end else if(state == IF) begin
            op1 <= 0;
            op2 <= 0;
        end else if(state == ID) begin
            case (opcode)
                7'b0110011: begin //`OP_SUB, `OP_SLT, `OP_SRL
                    op1 <= x[r1];
                    op2 <= x[r2];
                end
                7'b0010011: begin // `OP_ADDI
                    op1 <= x[r1];
                    op2 <= $signed(read_data[31:20]);
                end
                7'b0000011: begin // `OP_LW
                    op1 <= x[r1];
                    op2 <= $signed(read_data[31:20]);
                end
                7'b0100011: begin // `OP_SW
                    op1 <= x[r1];
                    op2 <= $signed({read_data[31:25], read_data[11:7]});
                end
                7'b1100011: begin // `OP_BEQ, `OP_BLT
                    op1 <= x[r1];
                    op2 <= x[r2];             
                end
                7'b1100111: begin // `OP_JALR
                    op1 <= x[r1];
                    op2 <= $signed(read_data[31:20]);
                end
                7'b0010111: begin // `OP_AUIPC
                    op1 <= PC;
                    op2 <= read_data[31:12] << 12;
                end
                7'b1010011: begin //OP_FSUB, OP_FMUL, OP_FCVTWS, OP_FCLASS
                    if(funct7 == `FUNCT7_FSUB) begin   // OP_FSUB
                        op1 <= fp[r1];
                        op2 <= fp[r2];
                    end
                    else if(funct7 == 7'b0001000) begin  // OP_FMUL
                        op1 <= fp[r1];
                        op2 <= fp[r2];
                    end
                    else if(funct7 == 7'b1100000) begin   // OP_FCVTWS
                        op1 <= fp[r1];
                        op2 <= 0;
                    end
                    else begin    // OP_FCLASS
                        op1 <= fp[r1];
                        op2 <= 0;
                    end
                end
                7'b0000111: begin // OP_FLW
                    op1 <= x[r1];
                    op2 <= $signed(read_data[31:20]);
                end
                7'b0100111: begin //OP_FSW
                    op1 <= x[r1];
                    op2 <= $signed({read_data[31:25], read_data[11:7]});           
                end
                7'b1110011: begin //OP_EOF
                    op1 <=0;
                    op2<=0;
                end
                default: begin
                    op1 <= 0;
                    op2 <= 0;
                end
            endcase
        end else if(state == EXEC) begin
            op1 <= op1;
            op2 <= op2;
        end else if(state == WB) begin
            op1 <= op1;
            op2 <= op2;
        end else begin
            op1 <= 0;
            op2 <= 0;
        end
    end
end

//opd
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        opd <= 0;
        opd_PC <= 0;
    end
    else begin
        if(state == IDLE) begin
            opd <= 0;
            opd_PC <= 0;
        end else if(state == IF) begin
            opd <= 0;
            opd_PC <= 0;
        end else if(state == ID) begin
            opd <= 0;
            opd_PC <= 0;
        end else if(state == EXEC) begin
            opd <= alu_result;
            opd_PC <= alu_PC_result;
        end else if(state == WB) begin
            opd <= opd;
            opd_PC <= opd_PC;
        end else begin
            opd <= opd;
            opd_PC <= opd_PC;
        end
    end
end

//status
always @ (posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        status <= `INVALID_TYPE;
    end else begin
        if(state == IDLE) begin
            status <= `INVALID_TYPE;
        end else if(state == IF) begin
            status <= `INVALID_TYPE;
        end else if(state == ID) begin
            case (opcode)
                7'b0110011: begin //`OP_SUB, `OP_SLT, `OP_SRL
                    status <= `R_TYPE;
                end
                7'b0010011: begin // `OP_ADDI
                    status <= `I_TYPE;
                end
                7'b0000011: begin // `OP_LW
                    status <= `I_TYPE;
                end
                7'b0100011: begin // `OP_SW
                    status <= `S_TYPE;
                end
                7'b1100011: begin // `OP_BEQ, `OP_BLT
                    status <= `B_TYPE;
                end
                7'b1100111: begin // `OP_JALR
                    status <= `I_TYPE;
                end
                7'b0010111: begin // `OP_AUIPC
                    status <= `U_TYPE;
                end
                7'b1010011: begin //OP_FSUB, OP_FMUL, OP_FCVTWS, OP_FCLASS
                    if(funct7 == `FUNCT7_FSUB) begin   // OP_FSUB
                        status <= `R_TYPE;
                    end
                    else if(funct7 == 7'b0001000) begin  // OP_FMUL
                        status <= `R_TYPE;
                    end
                    else if(funct7 == 7'b1100000) begin   // OP_FCVTWS
                        status <= `R_TYPE;
                    end
                    else begin    // OP_FCLASS
                        status <= `R_TYPE;
                    end
                end
                7'b0000111: begin // OP_FLW
                    status <= `I_TYPE;
                end
                7'b0100111: begin //OP_FSW
                    status <= `S_TYPE;       
                end
                7'b1110011: begin //OP_EOF
                    status <= `EOF_TYPE;
                end
                default: begin
                    status <= `INVALID_TYPE;
                end
            endcase
        end else if(state == EXEC) begin
            case (opcode)
                7'b0110011: begin //`OP_SUB, `OP_SLT, `OP_SRL
                    if(funct7 == 7'b0000000) begin //OP_SLT, OP_SRL
                        if(funct3 == 3'b010) begin // `FUNCT3_SLT
                            status <= `R_TYPE;
                        end
                        else begin //SRL
                            status <= `R_TYPE;                    
                        end
                    end
                    else begin //OP_SUB
                        if(alu_result > 33'sh07FFF_FFFF || alu_result < -33'sh08000_0000) begin
                            status <= `INVALID_TYPE;
                        end else begin
                            status <= `R_TYPE;
                        end
                    end
                end
                7'b0010011: begin // `OP_ADDI
                    if(alu_result > 33'sh07FFF_FFFF || alu_result < -33'sh08000_0000) begin
                        status <= `INVALID_TYPE;
                    end else begin
                        status <= `I_TYPE;
                    end
                end
                7'b0000011: begin // `OP_LW
                    if(alu_result >= 4096 && alu_result < 8192) begin
                        status <= `I_TYPE;
                    end
                    else begin
                        status <= `INVALID_TYPE;
                    end     
                end
                7'b0100011: begin // `OP_SW
                    if(alu_result >= 4096 && alu_result < 8192) begin
                        status <= `S_TYPE;
                    end
                    else begin
                        status <= `INVALID_TYPE;
                    end
                end
                7'b1100011: begin // `OP_BEQ, `OP_BLT
                    if(opd < 4096 && opd >= 0) begin
                        status <= `B_TYPE;
                    end
                    else status <= `INVALID_TYPE;
                end
                7'b1100111: begin // `OP_JALR
                    if(alu_PC_result < 4096 && alu_PC_result > 0) begin
                        status <= `I_TYPE;
                    end
                    else begin
                        status <= `INVALID_TYPE;
                    end
                end
                7'b0010111: begin // `OP_AUIPC
                    status <= `U_TYPE;
                end
                7'b1010011: begin //OP_FSUB, OP_FMUL, OP_FCVTWS, OP_FCLASS
                    if(funct7 == `FUNCT7_FSUB) begin   // OP_FSUB
                        if(op1[30:23] == 8'hff || op2[30:23] == 8'hff) begin
                            status <= `INVALID_TYPE;
                        end
                        else begin
                            status <= `R_TYPE;
                        end
                    end
                    else if(funct7 == 7'b0001000) begin  // OP_FMUL
                        if(op1[30:23] == 8'hff || op2[30:23] == 8'hff) begin
                            status <= `INVALID_TYPE;
                        end
                        else begin
                            status <= `R_TYPE;
                        end
                    end
                    else if(funct7 == 7'b1100000) begin   // OP_FCVTWS
                        if(op1[30:23] == 8'hff) begin
                            status <= `INVALID_TYPE;
                        end
                        else begin
                            status <= `R_TYPE;
                        end
                    end
                    else begin    // OP_FCLASS
                        status <= `R_TYPE;
                    end
                end
                7'b0000111: begin // OP_FLW
                    if(alu_result >= 4096 && alu_result < 8192) begin
                        status <= `I_TYPE;
                    end
                    else begin
                        status <= `INVALID_TYPE;
                    end 
                end
                7'b0100111: begin //OP_FSW
                    if(alu_result >= 4096 && alu_result < 8192) begin
                        status <= `S_TYPE;
                    end
                    else begin
                        status <= `INVALID_TYPE;
                    end          
                end
                7'b1110011: begin //OP_EOF
                    status <= `EOF_TYPE;
                end
                default: begin
                    status <= `INVALID_TYPE;
                end
            endcase
        end else if(state == WB) begin
            status <= status;
        end else begin
            status <= `INVALID_TYPE;
        end
    end
end

//4. WB
//WB: reg update or store in mem
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        for(i=0; i<32; i=i+1)begin
            x[i] <= 0;
            fp[i] <= 0;
        end 
    end else begin
        if(state == WB) begin
            case (status)
                `R_TYPE: begin
                    //opcode == `OP_SUB || opcode == `OP_SLT || opcode == `OP_SRL
                    if(opcode == 7'b0110011) x[rd] <= opd; 
                    else begin // FSUB, FMUL, FCVTWS, FCLASS
                        if(funct7 == `FUNCT7_FSUB || funct7 == `FUNCT7_FMUL) begin
                            fp[rd] <= opd;
                        end
                        else begin // FCVTWS, FCLASS
                            x[rd] <= opd;
                        end
                    end
                end
                `I_TYPE: begin
                    if(opcode == `OP_ADDI || opcode == `OP_JALR) begin
                        x[rd] <= opd;
                    end
                    else if(opcode ==`OP_LW) begin
                        x[rd] <= read_data;
                    end
                    else if(opcode == `OP_FLW) begin
                        fp[rd] <= read_data;
                    end
                end
                `S_TYPE: begin

                end
                `B_TYPE: begin
                    
                end
                `U_TYPE: begin
                    if(opcode == `OP_AUIPC) begin
                        x[rd] <= opd;
                    end
                end
                `INVALID_TYPE: begin
                    
                end
                `EOF_TYPE: begin
                    // nothing to do
                end
                default: begin
                    x[rd] <= x[rd];
                end
            endcase
        end
        // else if (state == WB) begin
        //     if(status == `I_TYPE) begin
        //         if(opcode ==`OP_LW) begin 
        //             x[rd] <= read_data;
        //         end
        //         else if(opcode == `OP_FLW) begin
        //             fp[rd] <= read_data;
        //         end
        //     end
        // end
    end
end

//write_data update(SW)
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        write_data <= 0;
    end else begin
        if(state == EXEC) begin
            if(status == `S_TYPE) begin
                if(opcode == `OP_SW) begin
                    write_data <= x[r2];
                end
                else if(opcode == `OP_FSW) begin
                    write_data <= fp[r2];
                end
            end 
            else write_data <= 0; 
        end 
        else write_data <= 0;
    end
end

//============================process end===============================

// reg signed[31:0] tmpd;
// reg signed[31:0] tmp1;
// reg signed[31:0] tmp2;
// assign tmpd = $signed({read_data[31],read_data[7],read_data[30:25],read_data[11:8]})<<1;
// assign tmp1 = x[6];
// assign tmp2 = x[7];



// ---------------------------------------------------------------------------
// Combinational Blocks
// ---------------------------------------------------------------------------
// ---- Write your conbinational block design here ---- //

// ---------------------------------------------------------------------------
// Sequential Block
// ---------------------------------------------------------------------------
// ---- Write your sequential block design here ---- //

endmodule