`timescale 1ns/10ps
module IOTDF( clk, rst, in_en, iot_in, fn_sel, busy, valid, iot_out);
input          clk;
input          rst;
input          in_en;
input  [7:0]   iot_in;
input  [2:0]   fn_sel;
output         busy;
output         valid;
output [127:0] iot_out;

//============reg declairation=================
reg         busy_o;
reg         valid_o;
reg [127:0] iot_out_o;
assign busy = busy_o;
assign valid = valid_o;
assign iot_out = iot_out_o;

reg [2:0] state;
reg [3:0] r_load_cnt;

parameter   IDLE = 3'd0, 
            LOAD = 3'd1,
            FUNCT1 = 3'd2,
            FUNCT2 = 3'd3,
            FUNCT3 = 3'd4,
            FUNCT3_2 = 3'd5,
            FUNCT4 = 3'd6,
            OUTPUT = 3'd7;

reg [4:0] round_cnt;

integer i;
//F1: Encrypt, F2: Decrypt
reg [63:0] left_half;
reg [63:0] right_half;
reg [27:0] sub_key [0:1]; //2 more bits for buffer shifted bits
reg [31:0] F_result;
reg [31:0] R_plain_txt;
reg [31:0] L_plain_txt;

//F3
reg [3:0] ptr;

//F4: sorting
reg [4:0] delay; //0 ~ 8, total: 9 stages
reg [127:0] array;
//============end reg declairation=================

//=======initial permutation table=================
//region
wire [63:0] init_permuted;
assign init_permuted[63] = right_half[6];
assign init_permuted[62] = right_half[14];
assign init_permuted[61] = right_half[22];
assign init_permuted[60] = right_half[30];
assign init_permuted[59] = right_half[38];
assign init_permuted[58] = right_half[46];
assign init_permuted[57] = right_half[54];
assign init_permuted[56] = right_half[62];
assign init_permuted[55] = right_half[4];
assign init_permuted[54] = right_half[12];
assign init_permuted[53] = right_half[20];
assign init_permuted[52] = right_half[28];
assign init_permuted[51] = right_half[36];
assign init_permuted[50] = right_half[44];
assign init_permuted[49] = right_half[52];
assign init_permuted[48] = right_half[60];
assign init_permuted[47] = right_half[2];
assign init_permuted[46] = right_half[10];
assign init_permuted[45] = right_half[18];
assign init_permuted[44] = right_half[26];
assign init_permuted[43] = right_half[34];
assign init_permuted[42] = right_half[42];
assign init_permuted[41] = right_half[50];
assign init_permuted[40] = right_half[58];
assign init_permuted[39] = right_half[0];
assign init_permuted[38] = right_half[8];
assign init_permuted[37] = right_half[16];
assign init_permuted[36] = right_half[24];
assign init_permuted[35] = right_half[32];
assign init_permuted[34] = right_half[40];
assign init_permuted[33] = right_half[48];
assign init_permuted[32] = right_half[56];
assign init_permuted[31] = right_half[7];
assign init_permuted[30] = right_half[15];
assign init_permuted[29] = right_half[23];
assign init_permuted[28] = right_half[31];
assign init_permuted[27] = right_half[39];
assign init_permuted[26] = right_half[47];
assign init_permuted[25] = right_half[55];
assign init_permuted[24] = right_half[63];
assign init_permuted[23] = right_half[5];
assign init_permuted[22] = right_half[13];
assign init_permuted[21] = right_half[21];
assign init_permuted[20] = right_half[29];
assign init_permuted[19] = right_half[37];
assign init_permuted[18] = right_half[45];
assign init_permuted[17] = right_half[53];
assign init_permuted[16] = right_half[61];
assign init_permuted[15] = right_half[3];
assign init_permuted[14] = right_half[11];
assign init_permuted[13] = right_half[19];
assign init_permuted[12] = right_half[27];
assign init_permuted[11] = right_half[35];
assign init_permuted[10] = right_half[43];
assign init_permuted[9] = right_half[51];
assign init_permuted[8] = right_half[59];
assign init_permuted[7] = right_half[1];
assign init_permuted[6] = right_half[9];
assign init_permuted[5] = right_half[17];
assign init_permuted[4] = right_half[25];
assign init_permuted[3] = right_half[33];
assign init_permuted[2] = right_half[41];
assign init_permuted[1] = right_half[49];
assign init_permuted[0] = right_half[57];
//endregion
//=======end initial permutation table==================

//=============PC1======================================
//region
wire [55:0] PC1;
assign PC1[55] = left_half[7];
assign PC1[54] = left_half[15];
assign PC1[53] = left_half[23];
assign PC1[52] = left_half[31];
assign PC1[51] = left_half[39];
assign PC1[50] = left_half[47];
assign PC1[49] = left_half[55];
assign PC1[48] = left_half[63];
assign PC1[47] = left_half[6];
assign PC1[46] = left_half[14];
assign PC1[45] = left_half[22];
assign PC1[44] = left_half[30];
assign PC1[43] = left_half[38];
assign PC1[42] = left_half[46];
assign PC1[41] = left_half[54];
assign PC1[40] = left_half[62];
assign PC1[39] = left_half[5];
assign PC1[38] = left_half[13];
assign PC1[37] = left_half[21];
assign PC1[36] = left_half[29];
assign PC1[35] = left_half[37];
assign PC1[34] = left_half[45];
assign PC1[33] = left_half[53];
assign PC1[32] = left_half[61];
assign PC1[31] = left_half[4];
assign PC1[30] = left_half[12];
assign PC1[29] = left_half[20];
assign PC1[28] = left_half[28];
assign PC1[27] = left_half[1];
assign PC1[26] = left_half[9];
assign PC1[25] = left_half[17];
assign PC1[24] = left_half[25];
assign PC1[23] = left_half[33];
assign PC1[22] = left_half[41];
assign PC1[21] = left_half[49];
assign PC1[20] = left_half[57];
assign PC1[19] = left_half[2];
assign PC1[18] = left_half[10];
assign PC1[17] = left_half[18];
assign PC1[16] = left_half[26];
assign PC1[15] = left_half[34];
assign PC1[14] = left_half[42];
assign PC1[13] = left_half[50];
assign PC1[12] = left_half[58];
assign PC1[11] = left_half[3];
assign PC1[10] = left_half[11];
assign PC1[9] = left_half[19];
assign PC1[8] = left_half[27];
assign PC1[7] = left_half[35];
assign PC1[6] = left_half[43];
assign PC1[5] = left_half[51];
assign PC1[4] = left_half[59];
assign PC1[3] = left_half[36];
assign PC1[2] = left_half[44];
assign PC1[1] = left_half[52];
assign PC1[0] = left_half[60];
//endregion
//===========end PC1====================================

//state control
reg [2:0] state_next;
always@ * begin
    case (state)
        IDLE: begin
            state_next = LOAD;
        end
        LOAD: begin
            if(r_load_cnt == 4'd15) begin
                case (fn_sel)
                    3'b001: begin
                        state_next = FUNCT1;
                    end
                    3'b010: begin
                        state_next = FUNCT2;
                    end
                    3'b011: begin
                        state_next = FUNCT3;
                    end
                    3'b100: begin
                        state_next = FUNCT4;
                    end
                    default: begin
                        state_next = IDLE;
                    end
                endcase

            end
            else state_next = LOAD;
        end
        FUNCT1: begin
            if(round_cnt == 5'd16) state_next = OUTPUT;
            else state_next = FUNCT1;
        end
        FUNCT2: begin
            if(round_cnt == 5'd16) state_next = OUTPUT;
            else state_next = FUNCT2;
        end
        FUNCT3: begin
            if(ptr == 4'd0) state_next = FUNCT3_2;
            else state_next = FUNCT3;
            // state_next = FUNCT3_2;
        end
        FUNCT3_2: begin
            // if(round_cnt == 5'd16) state_next = OUTPUT;
            // else state_next = FUNCT3;
            state_next = OUTPUT;
        end
        FUNCT4: begin
            if(delay == 5'd15) state_next = OUTPUT;
            else state_next = FUNCT4;
        end
        OUTPUT: begin
            state_next = LOAD;
        end
        default: begin
            state_next = IDLE;
        end
    endcase
end

always @(posedge clk or posedge rst) begin
    if(rst) begin
        state <= IDLE;
    end else begin
        state <= state_next;
    end
end

//FUNCT4 delay
always @(posedge clk or posedge rst) begin
    if(rst) begin
        delay <= 0;
    end else begin
        if(state == FUNCT4) begin
            if(delay != 4'd15) delay <= delay + 4'd1;
        end else begin
            delay <= 0;
        end
    end
end

//r_load_cnt
always @(posedge clk or posedge rst) begin
    if(rst) begin
        r_load_cnt <= 4'd0;
    end else begin
        if(state == LOAD && in_en) begin
            if(r_load_cnt != 4'd15) begin
                r_load_cnt <= r_load_cnt + 4'd1;
            end
        end
        else begin
            r_load_cnt <= 0;
        end
    end
end

//busy control
always @(posedge clk or posedge rst) begin
    if(rst) begin
        busy_o <= 1'd1;
    end else begin
        if(state == LOAD) begin
            if(r_load_cnt < 4'd14) busy_o <= 1'd0;
            else busy_o <= 1'd1;
        end else begin
            busy_o <= 1'd1;
        end
    end
end
 
//load data
//F1
wire [5:0] idx_left; //max idx = 63
wire [5:0] idx_right;
assign idx_left = r_load_cnt << 3;
assign idx_right = (r_load_cnt - 4'd8) << 3;
always @(posedge clk or posedge rst) begin
    if(rst) begin
        left_half <= 64'd0;
        right_half <= 64'd0;
    end else begin
        if(state == LOAD) begin
            if(r_load_cnt < 4'd8) begin
                right_half[idx_left+:8] <= iot_in;
            end else begin
                left_half[idx_right+:8] <= iot_in;
            end
        end
    end
end

//FUNCT1, FUNCT2 time control
always @(posedge clk or posedge rst) begin
    if(rst) begin
        round_cnt <= 5'd0;
    end else begin
        if(state == FUNCT1 || state == FUNCT2 || state == FUNCT3) begin
            if(round_cnt != 5'd16) round_cnt <= round_cnt + 4'd1;
        end else begin
            round_cnt <= 0;
        end
    end
end 

//sub-key generator
always @(posedge clk or posedge rst) begin
    if(rst) begin
        sub_key[0] <= 28'd0;
        sub_key[1] <= 28'd0;
    end else begin
        if(state == FUNCT1) begin
            case (round_cnt)
                5'd0: begin
                    sub_key[0] <= {PC1[26:0], PC1[27]};
                    sub_key[1] <= {PC1[54:28], PC1[55]};
                end
                5'd1, 5'd8, 5'd15: begin
                    sub_key[0] <= {sub_key[0][26:0], sub_key[0][27]};
                    sub_key[1] <= {sub_key[1][26:0], sub_key[1][27]};
                end
                default: begin
                    sub_key[0] <= {sub_key[0][25:0], sub_key[0][27:26]};
                    sub_key[1] <= {sub_key[1][25:0], sub_key[1][27:26]};
                end
            endcase
        end else if(state == FUNCT2) begin
            case (round_cnt)
                5'd0: begin
                    sub_key[0] <= PC1[27:0];
                    sub_key[1] <= PC1[55:28];
                end
                5'd1, 5'd8, 5'd15: begin
                    sub_key[0] <= {sub_key[0][0], sub_key[0][27:1]};
                    sub_key[1] <= {sub_key[1][0], sub_key[1][27:1]};
                end
                default: begin
                    sub_key[0] <= {sub_key[0][1:0], sub_key[0][27:2]};
                    sub_key[1] <= {sub_key[1][1:0], sub_key[1][27:2]};
                end
            endcase
        end
    end
end 

//==============PC2(K1~16)=====================================
//region
wire [55:0] comb_sub_key;
assign comb_sub_key = {sub_key[1], sub_key[0]};

wire [47:0] PC2; //result of PC2
assign PC2[47] = comb_sub_key[42];
assign PC2[46] = comb_sub_key[39];
assign PC2[45] = comb_sub_key[45];
assign PC2[44] = comb_sub_key[32];
assign PC2[43] = comb_sub_key[55];
assign PC2[42] = comb_sub_key[51];
assign PC2[41] = comb_sub_key[53];
assign PC2[40] = comb_sub_key[28];
assign PC2[39] = comb_sub_key[41];
assign PC2[38] = comb_sub_key[50];
assign PC2[37] = comb_sub_key[35];
assign PC2[36] = comb_sub_key[46];
assign PC2[35] = comb_sub_key[33];
assign PC2[34] = comb_sub_key[37];
assign PC2[33] = comb_sub_key[44];
assign PC2[32] = comb_sub_key[52];
assign PC2[31] = comb_sub_key[30];
assign PC2[30] = comb_sub_key[48];
assign PC2[29] = comb_sub_key[40];
assign PC2[28] = comb_sub_key[49];
assign PC2[27] = comb_sub_key[29];
assign PC2[26] = comb_sub_key[36];
assign PC2[25] = comb_sub_key[43];
assign PC2[24] = comb_sub_key[54];
assign PC2[23] = comb_sub_key[15];
assign PC2[22] = comb_sub_key[4];
assign PC2[21] = comb_sub_key[25];
assign PC2[20] = comb_sub_key[19];
assign PC2[19] = comb_sub_key[9];
assign PC2[18] = comb_sub_key[1];
assign PC2[17] = comb_sub_key[26];
assign PC2[16] = comb_sub_key[16];
assign PC2[15] = comb_sub_key[5];
assign PC2[14] = comb_sub_key[11];
assign PC2[13] = comb_sub_key[23];
assign PC2[12] = comb_sub_key[8];
assign PC2[11] = comb_sub_key[12];
assign PC2[10] = comb_sub_key[7];
assign PC2[9] = comb_sub_key[17];
assign PC2[8] = comb_sub_key[0];
assign PC2[7] = comb_sub_key[22];
assign PC2[6] = comb_sub_key[3];
assign PC2[5] = comb_sub_key[10];
assign PC2[4] = comb_sub_key[14];
assign PC2[3] = comb_sub_key[6];
assign PC2[2] = comb_sub_key[20];
assign PC2[1] = comb_sub_key[27];
assign PC2[0] = comb_sub_key[24];
//endregion
//============end PC2==================================

//F function
//============Expansion of F Function===================
//region
wire [47:0] R_Expansion;
assign R_Expansion[47] = R_plain_txt[0];
assign R_Expansion[46] = R_plain_txt[31];
assign R_Expansion[45] = R_plain_txt[30];
assign R_Expansion[44] = R_plain_txt[29];
assign R_Expansion[43] = R_plain_txt[28];
assign R_Expansion[42] = R_plain_txt[27];
assign R_Expansion[41] = R_plain_txt[28];
assign R_Expansion[40] = R_plain_txt[27];
assign R_Expansion[39] = R_plain_txt[26];
assign R_Expansion[38] = R_plain_txt[25];
assign R_Expansion[37] = R_plain_txt[24];
assign R_Expansion[36] = R_plain_txt[23];
assign R_Expansion[35] = R_plain_txt[24];
assign R_Expansion[34] = R_plain_txt[23];
assign R_Expansion[33] = R_plain_txt[22];
assign R_Expansion[32] = R_plain_txt[21];
assign R_Expansion[31] = R_plain_txt[20];
assign R_Expansion[30] = R_plain_txt[19];
assign R_Expansion[29] = R_plain_txt[20];
assign R_Expansion[28] = R_plain_txt[19];
assign R_Expansion[27] = R_plain_txt[18];
assign R_Expansion[26] = R_plain_txt[17];
assign R_Expansion[25] = R_plain_txt[16];
assign R_Expansion[24] = R_plain_txt[15];
assign R_Expansion[23] = R_plain_txt[16];
assign R_Expansion[22] = R_plain_txt[15];
assign R_Expansion[21] = R_plain_txt[14];
assign R_Expansion[20] = R_plain_txt[13];
assign R_Expansion[19] = R_plain_txt[12];
assign R_Expansion[18] = R_plain_txt[11];
assign R_Expansion[17] = R_plain_txt[12];
assign R_Expansion[16] = R_plain_txt[11];
assign R_Expansion[15] = R_plain_txt[10];
assign R_Expansion[14] = R_plain_txt[9];
assign R_Expansion[13] = R_plain_txt[8];
assign R_Expansion[12] = R_plain_txt[7];
assign R_Expansion[11] = R_plain_txt[8];
assign R_Expansion[10] = R_plain_txt[7];
assign R_Expansion[9] = R_plain_txt[6];
assign R_Expansion[8] = R_plain_txt[5];
assign R_Expansion[7] = R_plain_txt[4];
assign R_Expansion[6] = R_plain_txt[3];
assign R_Expansion[5] = R_plain_txt[4];
assign R_Expansion[4] = R_plain_txt[3];
assign R_Expansion[3] = R_plain_txt[2];
assign R_Expansion[2] = R_plain_txt[1];
assign R_Expansion[1] = R_plain_txt[0];
assign R_Expansion[0] = R_plain_txt[31];
//endregion
//=============end Expansion================

//R[n-1] XOR K[n]
reg [47:0] R_XOR_PC2;
always @(*) begin
    if(state == FUNCT1 || state == FUNCT2) begin
        if(round_cnt >= 1) begin
            R_XOR_PC2 = R_Expansion ^ PC2;
        end
        else begin
            R_XOR_PC2 = 48'd0;
        end
    end
    else begin
        R_XOR_PC2 = 48'd0;
    end
end

//S_BOX
reg [31:0] before_P;
//S1: R_XOR_PC2[47:42] => before_P[31:28]
always @* begin
    case (R_XOR_PC2[47:42])
        6'd0: before_P[31:28] = 4'd14;
        6'd1: before_P[31:28] = 4'd0;
        6'd2: before_P[31:28] = 4'd4;
        6'd3: before_P[31:28] = 4'd15;
        6'd4: before_P[31:28] = 4'd13;
        6'd5: before_P[31:28] = 4'd7;
        6'd6: before_P[31:28] = 4'd1;
        6'd7: before_P[31:28] = 4'd4;
        6'd8: before_P[31:28] = 4'd2;
        6'd9: before_P[31:28] = 4'd14;
        6'd10: before_P[31:28] = 4'd15;
        6'd11: before_P[31:28] = 4'd2;
        6'd12: before_P[31:28] = 4'd11;
        6'd13: before_P[31:28] = 4'd13;
        6'd14: before_P[31:28] = 4'd8;
        6'd15: before_P[31:28] = 4'd1;
        6'd16: before_P[31:28] = 4'd3;
        6'd17: before_P[31:28] = 4'd10;
        6'd18: before_P[31:28] = 4'd10;
        6'd19: before_P[31:28] = 4'd6;
        6'd20: before_P[31:28] = 4'd6;
        6'd21: before_P[31:28] = 4'd12;
        6'd22: before_P[31:28] = 4'd12;
        6'd23: before_P[31:28] = 4'd11;
        6'd24: before_P[31:28] = 4'd5;
        6'd25: before_P[31:28] = 4'd9;
        6'd26: before_P[31:28] = 4'd9;
        6'd27: before_P[31:28] = 4'd5;
        6'd28: before_P[31:28] = 4'd0;
        6'd29: before_P[31:28] = 4'd3;
        6'd30: before_P[31:28] = 4'd7;
        6'd31: before_P[31:28] = 4'd8;
        6'd32: before_P[31:28] = 4'd4;
        6'd33: before_P[31:28] = 4'd15;
        6'd34: before_P[31:28] = 4'd1;
        6'd35: before_P[31:28] = 4'd12;
        6'd36: before_P[31:28] = 4'd14;
        6'd37: before_P[31:28] = 4'd8;
        6'd38: before_P[31:28] = 4'd8;
        6'd39: before_P[31:28] = 4'd2;
        6'd40: before_P[31:28] = 4'd13;
        6'd41: before_P[31:28] = 4'd4;
        6'd42: before_P[31:28] = 4'd6;
        6'd43: before_P[31:28] = 4'd9;
        6'd44: before_P[31:28] = 4'd2;
        6'd45: before_P[31:28] = 4'd1;
        6'd46: before_P[31:28] = 4'd11;
        6'd47: before_P[31:28] = 4'd7;
        6'd48: before_P[31:28] = 4'd15;
        6'd49: before_P[31:28] = 4'd5;
        6'd50: before_P[31:28] = 4'd12;
        6'd51: before_P[31:28] = 4'd11;
        6'd52: before_P[31:28] = 4'd9;
        6'd53: before_P[31:28] = 4'd3;
        6'd54: before_P[31:28] = 4'd7;
        6'd55: before_P[31:28] = 4'd14;
        6'd56: before_P[31:28] = 4'd3;
        6'd57: before_P[31:28] = 4'd10;
        6'd58: before_P[31:28] = 4'd10;
        6'd59: before_P[31:28] = 4'd0;
        6'd60: before_P[31:28] = 4'd5;
        6'd61: before_P[31:28] = 4'd6;
        6'd62: before_P[31:28] = 4'd0;
        6'd63: before_P[31:28] = 4'd13;
        default: before_P[31:28] = 4'bxxxx;
    endcase
end
//S2: R_XOR_PC2[41:36] => before_P[27:24]
always @* begin
    case (R_XOR_PC2[41:36])
        6'd0: before_P[27:24] = 4'd15;
        6'd1: before_P[27:24] = 4'd3;
        6'd2: before_P[27:24] = 4'd1;
        6'd3: before_P[27:24] = 4'd13;
        6'd4: before_P[27:24] = 4'd8;
        6'd5: before_P[27:24] = 4'd4;
        6'd6: before_P[27:24] = 4'd14;
        6'd7: before_P[27:24] = 4'd7;
        6'd8: before_P[27:24] = 4'd6;
        6'd9: before_P[27:24] = 4'd15;
        6'd10: before_P[27:24] = 4'd11;
        6'd11: before_P[27:24] = 4'd2;
        6'd12: before_P[27:24] = 4'd3;
        6'd13: before_P[27:24] = 4'd8;
        6'd14: before_P[27:24] = 4'd4;
        6'd15: before_P[27:24] = 4'd14;
        6'd16: before_P[27:24] = 4'd9;
        6'd17: before_P[27:24] = 4'd12;
        6'd18: before_P[27:24] = 4'd7;
        6'd19: before_P[27:24] = 4'd0;
        6'd20: before_P[27:24] = 4'd2;
        6'd21: before_P[27:24] = 4'd1;
        6'd22: before_P[27:24] = 4'd13;
        6'd23: before_P[27:24] = 4'd10;
        6'd24: before_P[27:24] = 4'd12;
        6'd25: before_P[27:24] = 4'd6;
        6'd26: before_P[27:24] = 4'd0;
        6'd27: before_P[27:24] = 4'd9;
        6'd28: before_P[27:24] = 4'd5;
        6'd29: before_P[27:24] = 4'd11;
        6'd30: before_P[27:24] = 4'd10;
        6'd31: before_P[27:24] = 4'd5;
        6'd32: before_P[27:24] = 4'd0;
        6'd33: before_P[27:24] = 4'd13;
        6'd34: before_P[27:24] = 4'd14;
        6'd35: before_P[27:24] = 4'd8;
        6'd36: before_P[27:24] = 4'd7;
        6'd37: before_P[27:24] = 4'd10;
        6'd38: before_P[27:24] = 4'd11;
        6'd39: before_P[27:24] = 4'd1;
        6'd40: before_P[27:24] = 4'd10;
        6'd41: before_P[27:24] = 4'd3;
        6'd42: before_P[27:24] = 4'd4;
        6'd43: before_P[27:24] = 4'd15;
        6'd44: before_P[27:24] = 4'd13;
        6'd45: before_P[27:24] = 4'd4;
        6'd46: before_P[27:24] = 4'd1;
        6'd47: before_P[27:24] = 4'd2;
        6'd48: before_P[27:24] = 4'd5;
        6'd49: before_P[27:24] = 4'd11;
        6'd50: before_P[27:24] = 4'd8;
        6'd51: before_P[27:24] = 4'd6;
        6'd52: before_P[27:24] = 4'd12;
        6'd53: before_P[27:24] = 4'd7;
        6'd54: before_P[27:24] = 4'd6;
        6'd55: before_P[27:24] = 4'd12;
        6'd56: before_P[27:24] = 4'd9;
        6'd57: before_P[27:24] = 4'd0;
        6'd58: before_P[27:24] = 4'd3;
        6'd59: before_P[27:24] = 4'd5;
        6'd60: before_P[27:24] = 4'd2;
        6'd61: before_P[27:24] = 4'd14;
        6'd62: before_P[27:24] = 4'd15;
        6'd63: before_P[27:24] = 4'd9;
        default: before_P[27:24] = 4'bxxxx;
    endcase
end
//S3: R_XOR_PC2[35:30] => before_P[23:20]
always @* begin
    case (R_XOR_PC2[35:30])
        6'd0: before_P[23:20] = 4'd10;
        6'd1: before_P[23:20] = 4'd13;
        6'd2: before_P[23:20] = 4'd0;
        6'd3: before_P[23:20] = 4'd7;
        6'd4: before_P[23:20] = 4'd9;
        6'd5: before_P[23:20] = 4'd0;
        6'd6: before_P[23:20] = 4'd14;
        6'd7: before_P[23:20] = 4'd9;
        6'd8: before_P[23:20] = 4'd6;
        6'd9: before_P[23:20] = 4'd3;
        6'd10: before_P[23:20] = 4'd3;
        6'd11: before_P[23:20] = 4'd4;
        6'd12: before_P[23:20] = 4'd15;
        6'd13: before_P[23:20] = 4'd6;
        6'd14: before_P[23:20] = 4'd5;
        6'd15: before_P[23:20] = 4'd10;
        6'd16: before_P[23:20] = 4'd1;
        6'd17: before_P[23:20] = 4'd2;
        6'd18: before_P[23:20] = 4'd13;
        6'd19: before_P[23:20] = 4'd8;
        6'd20: before_P[23:20] = 4'd12;
        6'd21: before_P[23:20] = 4'd5;
        6'd22: before_P[23:20] = 4'd7;
        6'd23: before_P[23:20] = 4'd14;
        6'd24: before_P[23:20] = 4'd11;
        6'd25: before_P[23:20] = 4'd12;
        6'd26: before_P[23:20] = 4'd4;
        6'd27: before_P[23:20] = 4'd11;
        6'd28: before_P[23:20] = 4'd2;
        6'd29: before_P[23:20] = 4'd15;
        6'd30: before_P[23:20] = 4'd8;
        6'd31: before_P[23:20] = 4'd1;
        6'd32: before_P[23:20] = 4'd13;
        6'd33: before_P[23:20] = 4'd1;
        6'd34: before_P[23:20] = 4'd6;
        6'd35: before_P[23:20] = 4'd10;
        6'd36: before_P[23:20] = 4'd4;
        6'd37: before_P[23:20] = 4'd13;
        6'd38: before_P[23:20] = 4'd9;
        6'd39: before_P[23:20] = 4'd0;
        6'd40: before_P[23:20] = 4'd8;
        6'd41: before_P[23:20] = 4'd6;
        6'd42: before_P[23:20] = 4'd15;
        6'd43: before_P[23:20] = 4'd9;
        6'd44: before_P[23:20] = 4'd3;
        6'd45: before_P[23:20] = 4'd8;
        6'd46: before_P[23:20] = 4'd0;
        6'd47: before_P[23:20] = 4'd7;
        6'd48: before_P[23:20] = 4'd11;
        6'd49: before_P[23:20] = 4'd4;
        6'd50: before_P[23:20] = 4'd1;
        6'd51: before_P[23:20] = 4'd15;
        6'd52: before_P[23:20] = 4'd2;
        6'd53: before_P[23:20] = 4'd14;
        6'd54: before_P[23:20] = 4'd12;
        6'd55: before_P[23:20] = 4'd3;
        6'd56: before_P[23:20] = 4'd5;
        6'd57: before_P[23:20] = 4'd11;
        6'd58: before_P[23:20] = 4'd10;
        6'd59: before_P[23:20] = 4'd5;
        6'd60: before_P[23:20] = 4'd14;
        6'd61: before_P[23:20] = 4'd2;
        6'd62: before_P[23:20] = 4'd7;
        6'd63: before_P[23:20] = 4'd12;
        default: before_P[23:20] = 4'bxxxx;
    endcase
end
//S4: R_XOR_PC2[29:24] => before_P[19:16]
always @* begin
    case (R_XOR_PC2[29:24])
        6'd0: before_P[19:16] = 4'd7;
        6'd1: before_P[19:16] = 4'd13;
        6'd2: before_P[19:16] = 4'd13;
        6'd3: before_P[19:16] = 4'd8;
        6'd4: before_P[19:16] = 4'd14;
        6'd5: before_P[19:16] = 4'd11;
        6'd6: before_P[19:16] = 4'd3;
        6'd7: before_P[19:16] = 4'd5;
        6'd8: before_P[19:16] = 4'd0;
        6'd9: before_P[19:16] = 4'd6;
        6'd10: before_P[19:16] = 4'd6;
        6'd11: before_P[19:16] = 4'd15;
        6'd12: before_P[19:16] = 4'd9;
        6'd13: before_P[19:16] = 4'd0;
        6'd14: before_P[19:16] = 4'd10;
        6'd15: before_P[19:16] = 4'd3;
        6'd16: before_P[19:16] = 4'd1;
        6'd17: before_P[19:16] = 4'd4;
        6'd18: before_P[19:16] = 4'd2;
        6'd19: before_P[19:16] = 4'd7;
        6'd20: before_P[19:16] = 4'd8;
        6'd21: before_P[19:16] = 4'd2;
        6'd22: before_P[19:16] = 4'd5;
        6'd23: before_P[19:16] = 4'd12;
        6'd24: before_P[19:16] = 4'd11;
        6'd25: before_P[19:16] = 4'd1;
        6'd26: before_P[19:16] = 4'd12;
        6'd27: before_P[19:16] = 4'd10;
        6'd28: before_P[19:16] = 4'd4;
        6'd29: before_P[19:16] = 4'd14;
        6'd30: before_P[19:16] = 4'd15;
        6'd31: before_P[19:16] = 4'd9;
        6'd32: before_P[19:16] = 4'd10;
        6'd33: before_P[19:16] = 4'd3;
        6'd34: before_P[19:16] = 4'd6;
        6'd35: before_P[19:16] = 4'd15;
        6'd36: before_P[19:16] = 4'd9;
        6'd37: before_P[19:16] = 4'd0;
        6'd38: before_P[19:16] = 4'd0;
        6'd39: before_P[19:16] = 4'd6;
        6'd40: before_P[19:16] = 4'd12;
        6'd41: before_P[19:16] = 4'd10;
        6'd42: before_P[19:16] = 4'd11;
        6'd43: before_P[19:16] = 4'd1;
        6'd44: before_P[19:16] = 4'd7;
        6'd45: before_P[19:16] = 4'd13;
        6'd46: before_P[19:16] = 4'd13;
        6'd47: before_P[19:16] = 4'd8;
        6'd48: before_P[19:16] = 4'd15;
        6'd49: before_P[19:16] = 4'd9;
        6'd50: before_P[19:16] = 4'd1;
        6'd51: before_P[19:16] = 4'd4;
        6'd52: before_P[19:16] = 4'd3;
        6'd53: before_P[19:16] = 4'd5;
        6'd54: before_P[19:16] = 4'd14;
        6'd55: before_P[19:16] = 4'd11;
        6'd56: before_P[19:16] = 4'd5;
        6'd57: before_P[19:16] = 4'd12;
        6'd58: before_P[19:16] = 4'd2;
        6'd59: before_P[19:16] = 4'd7;
        6'd60: before_P[19:16] = 4'd8;
        6'd61: before_P[19:16] = 4'd2;
        6'd62: before_P[19:16] = 4'd4;
        6'd63: before_P[19:16] = 4'd14;
        default: before_P[19:16] = 4'bxxxx;
    endcase
end
//S5: R_XOR_PC2[23:18] => before_P[15:12]
always @* begin
    case (R_XOR_PC2[23:18])
        6'd0: before_P[15:12] = 4'd2;
        6'd1: before_P[15:12] = 4'd14;
        6'd2: before_P[15:12] = 4'd12;
        6'd3: before_P[15:12] = 4'd11;
        6'd4: before_P[15:12] = 4'd4;
        6'd5: before_P[15:12] = 4'd2;
        6'd6: before_P[15:12] = 4'd1;
        6'd7: before_P[15:12] = 4'd12;
        6'd8: before_P[15:12] = 4'd7;
        6'd9: before_P[15:12] = 4'd4;
        6'd10: before_P[15:12] = 4'd10;
        6'd11: before_P[15:12] = 4'd7;
        6'd12: before_P[15:12] = 4'd11;
        6'd13: before_P[15:12] = 4'd13;
        6'd14: before_P[15:12] = 4'd6;
        6'd15: before_P[15:12] = 4'd1;
        6'd16: before_P[15:12] = 4'd8;
        6'd17: before_P[15:12] = 4'd5;
        6'd18: before_P[15:12] = 4'd5;
        6'd19: before_P[15:12] = 4'd0;
        6'd20: before_P[15:12] = 4'd3;
        6'd21: before_P[15:12] = 4'd15;
        6'd22: before_P[15:12] = 4'd15;
        6'd23: before_P[15:12] = 4'd10;
        6'd24: before_P[15:12] = 4'd13;
        6'd25: before_P[15:12] = 4'd3;
        6'd26: before_P[15:12] = 4'd0;
        6'd27: before_P[15:12] = 4'd9;
        6'd28: before_P[15:12] = 4'd14;
        6'd29: before_P[15:12] = 4'd8;
        6'd30: before_P[15:12] = 4'd9;
        6'd31: before_P[15:12] = 4'd6;
        6'd32: before_P[15:12] = 4'd4;
        6'd33: before_P[15:12] = 4'd11;
        6'd34: before_P[15:12] = 4'd2;
        6'd35: before_P[15:12] = 4'd8;
        6'd36: before_P[15:12] = 4'd1;
        6'd37: before_P[15:12] = 4'd12;
        6'd38: before_P[15:12] = 4'd11;
        6'd39: before_P[15:12] = 4'd7;
        6'd40: before_P[15:12] = 4'd10;
        6'd41: before_P[15:12] = 4'd1;
        6'd42: before_P[15:12] = 4'd13;
        6'd43: before_P[15:12] = 4'd14;
        6'd44: before_P[15:12] = 4'd7;
        6'd45: before_P[15:12] = 4'd2;
        6'd46: before_P[15:12] = 4'd8;
        6'd47: before_P[15:12] = 4'd13;
        6'd48: before_P[15:12] = 4'd15;
        6'd49: before_P[15:12] = 4'd6;
        6'd50: before_P[15:12] = 4'd9;
        6'd51: before_P[15:12] = 4'd15;
        6'd52: before_P[15:12] = 4'd12;
        6'd53: before_P[15:12] = 4'd0;
        6'd54: before_P[15:12] = 4'd5;
        6'd55: before_P[15:12] = 4'd9;
        6'd56: before_P[15:12] = 4'd6;
        6'd57: before_P[15:12] = 4'd10;
        6'd58: before_P[15:12] = 4'd3;
        6'd59: before_P[15:12] = 4'd4;
        6'd60: before_P[15:12] = 4'd0;
        6'd61: before_P[15:12] = 4'd5;
        6'd62: before_P[15:12] = 4'd14;
        6'd63: before_P[15:12] = 4'd3;
        default: before_P[15:12] = 4'bxxxx;
    endcase
end
//S6: R_XOR_PC2[17:12] => before_P[11:8]
always @* begin
    case (R_XOR_PC2[17:12])
        6'd0: before_P[11:8] = 4'd12;
        6'd1: before_P[11:8] = 4'd10;
        6'd2: before_P[11:8] = 4'd1;
        6'd3: before_P[11:8] = 4'd15;
        6'd4: before_P[11:8] = 4'd10;
        6'd5: before_P[11:8] = 4'd4;
        6'd6: before_P[11:8] = 4'd15;
        6'd7: before_P[11:8] = 4'd2;
        6'd8: before_P[11:8] = 4'd9;
        6'd9: before_P[11:8] = 4'd7;
        6'd10: before_P[11:8] = 4'd2;
        6'd11: before_P[11:8] = 4'd12;
        6'd12: before_P[11:8] = 4'd6;
        6'd13: before_P[11:8] = 4'd9;
        6'd14: before_P[11:8] = 4'd8;
        6'd15: before_P[11:8] = 4'd5;
        6'd16: before_P[11:8] = 4'd0;
        6'd17: before_P[11:8] = 4'd6;
        6'd18: before_P[11:8] = 4'd13;
        6'd19: before_P[11:8] = 4'd1;
        6'd20: before_P[11:8] = 4'd3;
        6'd21: before_P[11:8] = 4'd13;
        6'd22: before_P[11:8] = 4'd4;
        6'd23: before_P[11:8] = 4'd14;
        6'd24: before_P[11:8] = 4'd14;
        6'd25: before_P[11:8] = 4'd0;
        6'd26: before_P[11:8] = 4'd7;
        6'd27: before_P[11:8] = 4'd11;
        6'd28: before_P[11:8] = 4'd5;
        6'd29: before_P[11:8] = 4'd3;
        6'd30: before_P[11:8] = 4'd11;
        6'd31: before_P[11:8] = 4'd8;
        6'd32: before_P[11:8] = 4'd9;
        6'd33: before_P[11:8] = 4'd4;
        6'd34: before_P[11:8] = 4'd14;
        6'd35: before_P[11:8] = 4'd3;
        6'd36: before_P[11:8] = 4'd15;
        6'd37: before_P[11:8] = 4'd2;
        6'd38: before_P[11:8] = 4'd5;
        6'd39: before_P[11:8] = 4'd12;
        6'd40: before_P[11:8] = 4'd2;
        6'd41: before_P[11:8] = 4'd9;
        6'd42: before_P[11:8] = 4'd8;
        6'd43: before_P[11:8] = 4'd5;
        6'd44: before_P[11:8] = 4'd12;
        6'd45: before_P[11:8] = 4'd15;
        6'd46: before_P[11:8] = 4'd3;
        6'd47: before_P[11:8] = 4'd10;
        6'd48: before_P[11:8] = 4'd7;
        6'd49: before_P[11:8] = 4'd11;
        6'd50: before_P[11:8] = 4'd0;
        6'd51: before_P[11:8] = 4'd14;
        6'd52: before_P[11:8] = 4'd4;
        6'd53: before_P[11:8] = 4'd1;
        6'd54: before_P[11:8] = 4'd10;
        6'd55: before_P[11:8] = 4'd7;
        6'd56: before_P[11:8] = 4'd1;
        6'd57: before_P[11:8] = 4'd6;
        6'd58: before_P[11:8] = 4'd13;
        6'd59: before_P[11:8] = 4'd0;
        6'd60: before_P[11:8] = 4'd11;
        6'd61: before_P[11:8] = 4'd8;
        6'd62: before_P[11:8] = 4'd6;
        6'd63: before_P[11:8] = 4'd13;
        default: before_P[11:8] = 4'bxxxx;
    endcase
end
//S7: R_XOR_PC2[11:6] => before_P[7:4]
always @* begin
    case (R_XOR_PC2[11:6])
        6'd0: before_P[7:4] = 4'd4;
        6'd1: before_P[7:4] = 4'd13;
        6'd2: before_P[7:4] = 4'd11;
        6'd3: before_P[7:4] = 4'd0;
        6'd4: before_P[7:4] = 4'd2;
        6'd5: before_P[7:4] = 4'd11;
        6'd6: before_P[7:4] = 4'd14;
        6'd7: before_P[7:4] = 4'd7;
        6'd8: before_P[7:4] = 4'd15;
        6'd9: before_P[7:4] = 4'd4;
        6'd10: before_P[7:4] = 4'd0;
        6'd11: before_P[7:4] = 4'd9;
        6'd12: before_P[7:4] = 4'd8;
        6'd13: before_P[7:4] = 4'd1;
        6'd14: before_P[7:4] = 4'd13;
        6'd15: before_P[7:4] = 4'd10;
        6'd16: before_P[7:4] = 4'd3;
        6'd17: before_P[7:4] = 4'd14;
        6'd18: before_P[7:4] = 4'd12;
        6'd19: before_P[7:4] = 4'd3;
        6'd20: before_P[7:4] = 4'd9;
        6'd21: before_P[7:4] = 4'd5;
        6'd22: before_P[7:4] = 4'd7;
        6'd23: before_P[7:4] = 4'd12;
        6'd24: before_P[7:4] = 4'd5;
        6'd25: before_P[7:4] = 4'd2;
        6'd26: before_P[7:4] = 4'd10;
        6'd27: before_P[7:4] = 4'd15;
        6'd28: before_P[7:4] = 4'd6;
        6'd29: before_P[7:4] = 4'd8;
        6'd30: before_P[7:4] = 4'd1;
        6'd31: before_P[7:4] = 4'd6;
        6'd32: before_P[7:4] = 4'd1;
        6'd33: before_P[7:4] = 4'd6;
        6'd34: before_P[7:4] = 4'd4;
        6'd35: before_P[7:4] = 4'd11;
        6'd36: before_P[7:4] = 4'd11;
        6'd37: before_P[7:4] = 4'd13;
        6'd38: before_P[7:4] = 4'd13;
        6'd39: before_P[7:4] = 4'd8;
        6'd40: before_P[7:4] = 4'd12;
        6'd41: before_P[7:4] = 4'd1;
        6'd42: before_P[7:4] = 4'd3;
        6'd43: before_P[7:4] = 4'd4;
        6'd44: before_P[7:4] = 4'd7;
        6'd45: before_P[7:4] = 4'd10;
        6'd46: before_P[7:4] = 4'd14;
        6'd47: before_P[7:4] = 4'd7;
        6'd48: before_P[7:4] = 4'd10;
        6'd49: before_P[7:4] = 4'd9;
        6'd50: before_P[7:4] = 4'd15;
        6'd51: before_P[7:4] = 4'd5;
        6'd52: before_P[7:4] = 4'd6;
        6'd53: before_P[7:4] = 4'd0;
        6'd54: before_P[7:4] = 4'd8;
        6'd55: before_P[7:4] = 4'd15;
        6'd56: before_P[7:4] = 4'd0;
        6'd57: before_P[7:4] = 4'd14;
        6'd58: before_P[7:4] = 4'd5;
        6'd59: before_P[7:4] = 4'd2;
        6'd60: before_P[7:4] = 4'd9;
        6'd61: before_P[7:4] = 4'd3;
        6'd62: before_P[7:4] = 4'd2;
        6'd63: before_P[7:4] = 4'd12;
        default: before_P[7:4] = 4'bxxxx;
    endcase
end
//S8: R_XOR_PC2[5:0] => before_P[3:0]
always @* begin
    case (R_XOR_PC2[5:0])
        6'd0: before_P[3:0] = 4'd13;
        6'd1: before_P[3:0] = 4'd1;
        6'd2: before_P[3:0] = 4'd2;
        6'd3: before_P[3:0] = 4'd15;
        6'd4: before_P[3:0] = 4'd8;
        6'd5: before_P[3:0] = 4'd13;
        6'd6: before_P[3:0] = 4'd4;
        6'd7: before_P[3:0] = 4'd8;
        6'd8: before_P[3:0] = 4'd6;
        6'd9: before_P[3:0] = 4'd10;
        6'd10: before_P[3:0] = 4'd15;
        6'd11: before_P[3:0] = 4'd3;
        6'd12: before_P[3:0] = 4'd11;
        6'd13: before_P[3:0] = 4'd7;
        6'd14: before_P[3:0] = 4'd1;
        6'd15: before_P[3:0] = 4'd4;
        6'd16: before_P[3:0] = 4'd10;
        6'd17: before_P[3:0] = 4'd12;
        6'd18: before_P[3:0] = 4'd9;
        6'd19: before_P[3:0] = 4'd5;
        6'd20: before_P[3:0] = 4'd3;
        6'd21: before_P[3:0] = 4'd6;
        6'd22: before_P[3:0] = 4'd14;
        6'd23: before_P[3:0] = 4'd11;
        6'd24: before_P[3:0] = 4'd5;
        6'd25: before_P[3:0] = 4'd0;
        6'd26: before_P[3:0] = 4'd0;
        6'd27: before_P[3:0] = 4'd14;
        6'd28: before_P[3:0] = 4'd12;
        6'd29: before_P[3:0] = 4'd9;
        6'd30: before_P[3:0] = 4'd7;
        6'd31: before_P[3:0] = 4'd2;
        6'd32: before_P[3:0] = 4'd7;
        6'd33: before_P[3:0] = 4'd2;
        6'd34: before_P[3:0] = 4'd11;
        6'd35: before_P[3:0] = 4'd1;
        6'd36: before_P[3:0] = 4'd4;
        6'd37: before_P[3:0] = 4'd14;
        6'd38: before_P[3:0] = 4'd1;
        6'd39: before_P[3:0] = 4'd7;
        6'd40: before_P[3:0] = 4'd9;
        6'd41: before_P[3:0] = 4'd4;
        6'd42: before_P[3:0] = 4'd12;
        6'd43: before_P[3:0] = 4'd10;
        6'd44: before_P[3:0] = 4'd14;
        6'd45: before_P[3:0] = 4'd8;
        6'd46: before_P[3:0] = 4'd2;
        6'd47: before_P[3:0] = 4'd13;
        6'd48: before_P[3:0] = 4'd0;
        6'd49: before_P[3:0] = 4'd15;
        6'd50: before_P[3:0] = 4'd6;
        6'd51: before_P[3:0] = 4'd12;
        6'd52: before_P[3:0] = 4'd10;
        6'd53: before_P[3:0] = 4'd9;
        6'd54: before_P[3:0] = 4'd13;
        6'd55: before_P[3:0] = 4'd0;
        6'd56: before_P[3:0] = 4'd15;
        6'd57: before_P[3:0] = 4'd3;
        6'd58: before_P[3:0] = 4'd3;
        6'd59: before_P[3:0] = 4'd5;
        6'd60: before_P[3:0] = 4'd5;
        6'd61: before_P[3:0] = 4'd6;
        6'd62: before_P[3:0] = 4'd8;
        6'd63: before_P[3:0] = 4'd11;
        default: before_P[3:0] = 4'bxxxx;
    endcase
end

//=================P_table======================
wire [31:0] after_p;
assign after_p[31] = before_P[16];
assign after_p[30] = before_P[25];
assign after_p[29] = before_P[12];
assign after_p[28] = before_P[11];
assign after_p[27] = before_P[3];
assign after_p[26] = before_P[20];
assign after_p[25] = before_P[4];
assign after_p[24] = before_P[15];
assign after_p[23] = before_P[31];
assign after_p[22] = before_P[17];
assign after_p[21] = before_P[9];
assign after_p[20] = before_P[6];
assign after_p[19] = before_P[27];
assign after_p[18] = before_P[14];
assign after_p[17] = before_P[1];
assign after_p[16] = before_P[22];
assign after_p[15] = before_P[30];
assign after_p[14] = before_P[24];
assign after_p[13] = before_P[8];
assign after_p[12] = before_P[18];
assign after_p[11] = before_P[0];
assign after_p[10] = before_P[5];
assign after_p[9] = before_P[29];
assign after_p[8] = before_P[23];
assign after_p[7] = before_P[13];
assign after_p[6] = before_P[19];
assign after_p[5] = before_P[2];
assign after_p[4] = before_P[26];
assign after_p[3] = before_P[10];
assign after_p[2] = before_P[21];
assign after_p[1] = before_P[28];
assign after_p[0] = before_P[7];
//=====================end P table=========================

//L_XOR_Fout(after_p)
wire [31:0] L_XOR_Fout;
assign L_XOR_Fout = L_plain_txt ^ after_p;

//each round
//switch R and L
always @(posedge clk or posedge rst) begin
    if(rst) begin
        R_plain_txt <= 32'd0;
        L_plain_txt <= 32'd0;
    end else begin
        if(state == FUNCT1 || state == FUNCT2) begin
            if(round_cnt == 0) begin
                R_plain_txt <= init_permuted[31:0];
                L_plain_txt <= init_permuted[63:32];
            end else if(round_cnt == 16) begin
                L_plain_txt <= L_XOR_Fout;
                R_plain_txt <= R_plain_txt;
            end else begin
                L_plain_txt <= R_plain_txt;
                R_plain_txt <= L_XOR_Fout;
            end
        end
    end
end

//===========Final_permutation===========================
//region
wire [63:0] comb_txt;
assign comb_txt = {L_plain_txt, R_plain_txt};

wire [63:0] ciphertext;
assign ciphertext[63] = comb_txt[24];
assign ciphertext[62] = comb_txt[56];
assign ciphertext[61] = comb_txt[16];
assign ciphertext[60] = comb_txt[48];
assign ciphertext[59] = comb_txt[8];
assign ciphertext[58] = comb_txt[40];
assign ciphertext[57] = comb_txt[0];
assign ciphertext[56] = comb_txt[32];
assign ciphertext[55] = comb_txt[25];
assign ciphertext[54] = comb_txt[57];
assign ciphertext[53] = comb_txt[17];
assign ciphertext[52] = comb_txt[49];
assign ciphertext[51] = comb_txt[9];
assign ciphertext[50] = comb_txt[41];
assign ciphertext[49] = comb_txt[1];
assign ciphertext[48] = comb_txt[33];
assign ciphertext[47] = comb_txt[26];
assign ciphertext[46] = comb_txt[58];
assign ciphertext[45] = comb_txt[18];
assign ciphertext[44] = comb_txt[50];
assign ciphertext[43] = comb_txt[10];
assign ciphertext[42] = comb_txt[42];
assign ciphertext[41] = comb_txt[2];
assign ciphertext[40] = comb_txt[34];
assign ciphertext[39] = comb_txt[27];
assign ciphertext[38] = comb_txt[59];
assign ciphertext[37] = comb_txt[19];
assign ciphertext[36] = comb_txt[51];
assign ciphertext[35] = comb_txt[11];
assign ciphertext[34] = comb_txt[43];
assign ciphertext[33] = comb_txt[3];
assign ciphertext[32] = comb_txt[35];
assign ciphertext[31] = comb_txt[28];
assign ciphertext[30] = comb_txt[60];
assign ciphertext[29] = comb_txt[20];
assign ciphertext[28] = comb_txt[52];
assign ciphertext[27] = comb_txt[12];
assign ciphertext[26] = comb_txt[44];
assign ciphertext[25] = comb_txt[4];
assign ciphertext[24] = comb_txt[36];
assign ciphertext[23] = comb_txt[29];
assign ciphertext[22] = comb_txt[61];
assign ciphertext[21] = comb_txt[21];
assign ciphertext[20] = comb_txt[53];
assign ciphertext[19] = comb_txt[13];
assign ciphertext[18] = comb_txt[45];
assign ciphertext[17] = comb_txt[5];
assign ciphertext[16] = comb_txt[37];
assign ciphertext[15] = comb_txt[30];
assign ciphertext[14] = comb_txt[62];
assign ciphertext[13] = comb_txt[22];
assign ciphertext[12] = comb_txt[54];
assign ciphertext[11] = comb_txt[14];
assign ciphertext[10] = comb_txt[46];
assign ciphertext[9] = comb_txt[6];
assign ciphertext[8] = comb_txt[38];
assign ciphertext[7] = comb_txt[31];
assign ciphertext[6] = comb_txt[63];
assign ciphertext[5] = comb_txt[23];
assign ciphertext[4] = comb_txt[55];
assign ciphertext[3] = comb_txt[15];
assign ciphertext[2] = comb_txt[47];
assign ciphertext[1] = comb_txt[7];
assign ciphertext[0] = comb_txt[39];

//F3
wire [127:0] data;
assign data = {left_half, right_half};

always @(posedge clk or posedge rst) begin
    if(rst) begin
        ptr <= 4'd15;
    end else begin
        if(state == FUNCT3) begin
            ptr <= ptr - 1;
        end else begin
            ptr <= 4'd15;
        end
    end
end

wire [6:0] ptr_data;
assign ptr_data = ptr << 3;

wire [7:0] data_piece;
assign data_piece = data[ptr_data+:8];

reg [2:0] CRC;
wire [3:0] gen;
assign gen = 4'b1101;

wire [10:0] dividend;
assign dividend = {CRC, data_piece};

reg [3:0] buffer[0:7];
always @ * begin
    if(state == FUNCT3) begin
        buffer[0] = dividend[10:7] ^ (gen & {4{dividend[10]}});
        buffer[1] = {buffer[0][2:0], dividend[6]} ^ (gen & {4{buffer[0][2]}});
        buffer[2] = {buffer[1][2:0], dividend[5]} ^ (gen & {4{buffer[1][2]}});
        buffer[3] = {buffer[2][2:0], dividend[4]} ^ (gen & {4{buffer[2][2]}});
        buffer[4] = {buffer[3][2:0], dividend[3]} ^ (gen & {4{buffer[3][2]}});
        buffer[5] = {buffer[4][2:0], dividend[2]} ^ (gen & {4{buffer[4][2]}});
        buffer[6] = {buffer[5][2:0], dividend[1]} ^ (gen & {4{buffer[5][2]}});
        buffer[7] = {buffer[6][2:0], dividend[0]} ^ (gen & {4{buffer[6][2]}});
    end else begin
        buffer[0] = 4'd0;
        buffer[1] = 4'd0;
        buffer[2] = 4'd0;
        buffer[3] = 4'd0;
        buffer[4] = 4'd0;
        buffer[5] = 4'd0;
        buffer[6] = 4'd0;
        buffer[7] = 4'd0;
    end
end

always @(posedge clk or posedge rst) begin
    if(rst) begin
        CRC <= 3'd0;
    end else begin
        if(state == FUNCT3) begin
            CRC <= buffer[7][2:0];
        end else begin
            CRC <= 3'd0;
        end
    end
end

wire [5:0]final_dividend;
assign final_dividend = {CRC, 3'b000};

reg [3:0] final_buffer[0:2];
always @ * begin
    if(state == FUNCT3_2) begin
        final_buffer[0] = final_dividend[5:2] ^ (gen & {4{final_dividend[5]}});
        final_buffer[1] = {final_buffer[0][2:0], final_dividend[1]} ^ (gen & {4{final_buffer[0][2]}});
        final_buffer[2] = {final_buffer[1][2:0], final_dividend[0]} ^ (gen & {4{final_buffer[1][2]}});
    end else begin
        final_buffer[0] = 4'd0;
        final_buffer[1] = 4'd0;
        final_buffer[2] = 4'd0;
    end
end

// F4 Sorter 
wire [7:0] sort_pipe [0:16]; //  17  wire (0~16)
assign sort_pipe[0] = iot_in;

wire [7:0] stored_data [0:15];
reg       f4_enable;

//f4_enable = (in_en && fn_sel == 3'b100);
always @(posedge clk or posedge rst) begin
    if(rst) begin
        f4_enable <= 0;
    end else begin
        if(fn_sel == 3'b100) begin
            if(state == LOAD || state == FUNCT4) begin
                f4_enable <= 1;
            end else begin
                f4_enable <= 0;
            end
        end
        
    end
end

genvar idx;
generate
    for (idx = 0; idx < 16; idx = idx + 1) begin : SORT_CELL_PIPELINE
        InsertionCell u_cell (
            .clk(clk),
            .rst(rst),
            .en(f4_enable),
            .state_insert(state),
            .data_in(sort_pipe[idx]),   
            .data_out(sort_pipe[idx+1]),
            .stored_val(stored_data[idx])
        );
    end
endgenerate

always @(posedge clk or posedge rst) begin
    if(rst) begin
        valid_o <= 1'd0;
    end else begin
        if(state == OUTPUT) begin
            valid_o <= 1'd1;
        end else begin
            valid_o <= 1'd0;
        end
    end
end

//output
always @(posedge clk or posedge rst) begin
    if(rst) begin
        iot_out_o <= 128'd0;
        // valid_o <= 1'd0;
    end else begin
        if(state ==LOAD || state == FUNCT4) begin
            if(fn_sel == 3'b100) begin
                iot_out_o[127:120] <= stored_data[0]; 
                iot_out_o[119:112] <= stored_data[1]; 
                iot_out_o[111:104] <= stored_data[2]; 
                iot_out_o[103:96]  <= stored_data[3]; 
                iot_out_o[95:88]   <= stored_data[4];
                iot_out_o[87:80]   <= stored_data[5];
                iot_out_o[79:72]   <= stored_data[6];
                iot_out_o[71:64]   <= stored_data[7];
                iot_out_o[63:56]   <= stored_data[8];
                iot_out_o[55:48]   <= stored_data[9];
                iot_out_o[47:40]   <= stored_data[10];
                iot_out_o[39:32]   <= stored_data[11];
                iot_out_o[31:24]   <= stored_data[12];
                iot_out_o[23:16]   <= stored_data[13];
                iot_out_o[15:8]    <= stored_data[14]; 
                iot_out_o[7:0]     <= stored_data[15]; 
            end
        end else if(state == FUNCT3_2) begin
            if(fn_sel == 3'b011) iot_out_o <= {125'd0, final_buffer[2][2:0]};
        end else if(state == OUTPUT) begin
            if(fn_sel == 3'b001 || fn_sel == 3'b010) begin
                iot_out_o <= {left_half, ciphertext};
            end
        end     
    end
end

endmodule

//F4: sorting cell
module InsertionCell (
    input clk,
    input rst,
    input en,          
    input [2:0] state_insert,
    input [7:0] data_in,     
    output reg [7:0] data_out,
    output reg [7:0] stored_val
);

    // reg [7:0] stored_val; 
    wire [7:0] max_val, min_val;

    // 1. compare datain and stored data
    CompareSwap_8bit u_cas (
        .A_in(data_in),
        .B_in(stored_val),
        .A_out(max_val),  // larger
        .B_out(min_val)   // smaller
    );

    // 2. update reg
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            stored_val <= 8'h00; 
            data_out   <= 8'h00;
            // data_stored <= 8'h00;
        end else if (en) begin
            if(state_insert == 3'd1 || state_insert == 3'd6) begin
                stored_val <= max_val;
                // data_stored <= max_val;
                data_out   <= min_val;
            end else begin
                stored_val <= 8'h00;
                // data_stored <= 8'h00;
                data_out <= 8'h00;
            end
        end
    end

endmodule

//F4: Compare and Swap
module CompareSwap_8bit (
    input  [7:0] A_in,
    input  [7:0] B_in,
    output [7:0] A_out,  //  (Max)
    output [7:0] B_out   //  (Min)
);
    assign A_out = (A_in > B_in) ? A_in : B_in;
    assign B_out = (A_in > B_in) ? B_in : A_in;

endmodule