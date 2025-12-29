module bch(
    input         clk,
    input         rstn,
    input         mode,
    input  [1:0]  code,
    input         set,
    input  [63:0] idata,
    output        ready,
    output        finish,
    output [9:0]  odata
);

//====================================================================
// State encoding (control path)
//====================================================================
localparam IDLE       = 4'd0;
localparam LOAD       = 4'd1;
localparam SOFT       = 4'd2;
localparam SYN        = 4'd3;
localparam BM_INIT    = 4'd4;
localparam BM_UPDATE1 = 4'd5;
localparam BM_UPDATE2 = 4'd6;
localparam CHIEN      = 4'd7;
localparam CORRE      = 4'd8;
localparam BUFF1      = 4'd9;
localparam BUFF2      = 4'd10;
localparam OUT        = 4'd11;
localparam DONE       = 4'd12;

//=========================== reg ====================================
reg  [3:0] state;

reg  [10:0] cnt;          // main counter
reg  [3:0] idx_cnt;      // BM iteration counter
reg  [1:0] count_in;     // candidate
reg  [10:0] syn_cnt;      // syndrome round count
reg  [1:0] cand_cnt; // soft decode round count
reg [1023:0] llr;
reg [3:0] is_failed ;
reg [9:0] syndrome [0:8];

reg [10:0] ans [0:3][0:3];
reg [3:0] err_cnt;

reg [9:0] ans_list [0:5];

reg [3:0] ptr1;
reg [3:0] ptr2;

reg [1:0] cor_max_idx;
reg [3:0] total_outputs;

reg        ready_r;
reg        finish_r;
reg  [10:0] odata_r;

integer i, j, k;
//========================= end reg ==================================

// Derived control parameters
wire synd_all_zero;
assign synd_all_zero = 1'b0;

wire [2:0] max_t;
assign max_t = (code == 2'd3) ? 3'd4 : 3'd2;

wire [3:0] twice_t;
assign twice_t = (code == 2'd3) ? 4'd8 : 4'd4;

wire [10:0] k_value;
assign k_value = (code == 2'd1) ? 10'd51  :
                 (code == 2'd2) ? 10'd239 :
                                 10'd983;

// CHIEN (code length - 1)
wire [10:0] max_val;
assign max_val = (code == 2'd1) ? 10'd63  :
                 (code == 2'd2) ? 10'd255 :
                                 10'd1023;

wire [3:0] m_value;
assign m_value = (code == 2'd1) ? 4'd6 :
                 (code == 2'd2) ? 4'd8 :
                                 4'd10;

//state control
reg [3:0] state_next;
always @* begin
    state_next = state;
    case (state)
        IDLE: begin
            if (set) state_next = LOAD;
            else     state_next = IDLE;
        end
        LOAD: begin
            if (mode == 1'b0) begin
                // hard decision
                case (code)
                    2'd1: state_next = (cnt == 10'd7  ) ? SYN : LOAD;
                    2'd2: state_next = (cnt == 10'd31 ) ? SYN : LOAD;
                    2'd3: state_next = (cnt == 10'd127) ? SYN : LOAD;
                    default: state_next = LOAD;
                endcase
            end else begin
                // soft decision
                case (code)
                    2'd1: state_next = (cnt == 10'd7 ) ? SOFT : LOAD;
                    2'd2: state_next = (cnt == 10'd31 ) ? SOFT : LOAD;
                    2'd3: state_next = (cnt == 10'd127) ? SOFT : LOAD;
                    default: state_next = LOAD;
                endcase
            end
        end
        SOFT: begin
            case (code)
                2'd1: state_next = (cnt == 10'd15 ) ? SYN : SOFT;
                2'd2: state_next = (cnt == 10'd63 ) ? SYN : SOFT;
                2'd3: state_next = (cnt == 10'd255) ? SYN : SOFT;
                default: state_next = SYN;
            endcase
        end
        // SYN: syndrome, if all zero then OUT, or go in to BM
        SYN: begin
            if (synd_all_zero) begin
                state_next = OUT;
            end else begin
                case (code)
                    2'd1: state_next = (cnt == 10'd62  ) ? BM_INIT : SYN;
                    2'd2: state_next = (cnt == 10'd254 ) ? BM_INIT : SYN;
                    2'd3: state_next = (cnt == 10'd1022) ? BM_INIT : SYN;
                    default: state_next = BM_INIT;
                endcase
            end
        end
        // BM delta
        BM_INIT: begin
            state_next = BM_UPDATE1;
        end
        // BM update sigma (phase 1)
        BM_UPDATE1: begin
            state_next = BM_UPDATE2;
        end
        // BM update sigma (phase 2)
        BM_UPDATE2: begin
            case (code)
                2'd1: state_next = (cnt == 10'd3) ? CHIEN : BM_UPDATE1;
                2'd2: state_next = (cnt == 10'd3) ? CHIEN : BM_UPDATE1;
                2'd3: state_next = (cnt == 10'd7) ? CHIEN : BM_UPDATE1;
                default: state_next = CHIEN;
            endcase
        end

        CHIEN: begin
            if(mode == 0) state_next = (cnt == max_val - 1) ? OUT : CHIEN;
            else state_next = (cnt == max_val - 1) ? CORRE : CHIEN;
        end
        CORRE: begin
            state_next = (cnt == max_val) ? BUFF1 : CORRE;
        end
        BUFF1: begin
            if(cand_cnt == 2'd3) state_next = BUFF2;
            else state_next = SYN;
        end
        BUFF2: state_next = OUT;
        OUT: begin
            if(mode == 0) begin
                if(err_cnt == 0) state_next = LOAD;
                else state_next = (cnt == err_cnt - 1) ? LOAD : OUT;
            end else begin
               if(cnt == total_outputs - 1) state_next = LOAD;
               else state_next = OUT; 
            end
        end

        DONE: begin
            state_next = DONE;
        end

        default: state_next = IDLE;
    endcase
end

always @(posedge clk or negedge rstn) begin
    if (!rstn) state <= IDLE;
    else       state <= state_next;
end

// cnt: main counter
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        cnt <= 10'd0;
    end else begin
        case (state)
            IDLE: cnt <= 10'd0;

            LOAD: begin
                if (ready_r) begin
                    if (mode == 1'b0) begin
                        case (code)
                            2'd1: cnt <= (cnt == 10'd7  ) ? 10'd0 : (cnt + 1'b1);
                            2'd2: cnt <= (cnt == 10'd31 ) ? 10'd0 : (cnt + 1'b1);
                            2'd3: cnt <= (cnt == 10'd127) ? 10'd0 : (cnt + 1'b1);
                            default: cnt <= 10'd0;
                        endcase
                    end else begin
                        case (code)
                            2'd1: cnt <= (cnt == 10'd7 ) ? 10'd0 : (cnt + 1'b1);
                            2'd2: cnt <= (cnt == 10'd31 ) ? 10'd0 : (cnt + 1'b1);
                            2'd3: cnt <= (cnt == 10'd127) ? 10'd0 : (cnt + 1'b1);
                            default: cnt <= 10'd0;
                        endcase
                    end
                end
            end

            SOFT: begin
                case (code)
                    2'd1: cnt <= (cnt == 10'd15 ) ? 10'd0 : (cnt + 1'b1);
                    2'd2: cnt <= (cnt == 10'd63 ) ? 10'd0 : (cnt + 1'b1);
                    2'd3: cnt <= (cnt == 10'd255) ? 10'd0 : (cnt + 1'b1);
                    default: cnt <= 10'd0;
                endcase
            end

            SYN: begin
                case (code)
                    2'd1: cnt <= (cnt == 10'd62  ) ? 10'd0 : (cnt + 1'b1);
                    2'd2: cnt <= (cnt == 10'd254 ) ? 10'd0 : (cnt + 1'b1);
                    2'd3: cnt <= (cnt == 10'd1022) ? 10'd0 : (cnt + 1'b1);
                    default: cnt <= 10'd0;
                endcase
            end

            BM_INIT:    cnt <= 10'd0;
            BM_UPDATE1: cnt <= cnt;

            BM_UPDATE2: begin
                case (code)
                    2'd1: cnt <= (cnt == 10'd3) ? 10'd0 : (cnt + 1'b1);
                    2'd2: cnt <= (cnt == 10'd3) ? 10'd0 : (cnt + 1'b1);
                    2'd3: cnt <= (cnt == 10'd7) ? 10'd0 : (cnt + 1'b1);
                    default: cnt <= 10'd0;
                endcase
            end
            CHIEN: cnt <= (cnt == max_val - 1) ? 10'd0 : (cnt + 1'b1);
            CORRE: cnt <= (cnt == max_val) ? 10'd0 : (cnt + 1'b1);
            BUFF1: cnt <= 10'd0;
            BUFF2: cnt <= 10'd0;
            OUT: begin
                if(mode == 0) begin
                    if(err_cnt == 0) cnt <= 0;
                    else cnt <= (cnt == err_cnt - 1) ? 10'd0 : (cnt + 1'b1);
                end
                else begin
                    cnt <= (cnt == total_outputs - 1) ? 10'd0 : (cnt + 1'b1);
                end
            end

            DONE: cnt <= 10'd0;

            default: cnt <= 10'd0;
        endcase
    end
end

// count_in: candidate
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        count_in <= 2'd0;
    end else begin
        case (state)
            IDLE: count_in <= 2'd0;

            OUT: begin
                if (cnt == max_t - 1) count_in <= count_in + 1'b1;
            end

            default: begin
                // hold
            end
        endcase
    end
end

//====================================================================
// soft_decode 
//====================================================================
reg [63:0] idata_r;
always @(posedge clk or negedge rstn)begin
  if(!rstn) idata_r <= 0;
  else if(state==LOAD && ready_r) idata_r <= idata;
end

//cand_cnt: candidate counter
always @(posedge clk) begin
	if(!rstn) begin
		cand_cnt <= 2'd0;
    end else begin
        if(mode == 1) begin
            if(state == BUFF1) begin
                if(state_next == SYN) begin
                    if(cand_cnt != 2'd3) cand_cnt <= cand_cnt + 2'd1;
                end
            end else if(state == LOAD) begin
                cand_cnt <= 2'd0;
            end
        end
	end
end

// soft decode 輸入處理: 初始化
reg [7:0] llr_soft   [0:1023];
reg [7:0] llr_soft_n [0:1023];

always @(posedge clk) begin
	if(!rstn) begin
		for(i=0; i<1024; i=i+1) begin
			llr_soft [i] <= 0;
		end
	end
	else begin
		for(i=0; i<1024; i=i+1) begin
			llr_soft [i] <= llr_soft_n [i];
		end
	end
end

// (cnt * 8) == (cnt << 3) == ({cnt, 3'b000})
wire [12:0] llr_idx;
assign llr_idx = {cnt, 3'b000};

// 將所有idata轉成正數
always @* begin
    for(i=0; i<1024; i=i+1) begin
        llr_soft_n [i] = llr_soft [i];
    end
    if(state == LOAD) begin
        for(i=0; i<8; i=i+1) begin
            llr_soft_n [llr_idx + i] = (idata_r[(63-(i<<3))])? (~idata_r[(63-(i<<3))-:8])+1:idata_r[(63-(i<<3))-:8];
        end
    end
end

// 1. 新增一組 Register 存原始數值 (Raw Signed Data)
reg signed [7:0] llr_raw   [0:1023];
reg signed [7:0] llr_raw_n [0:1023];

// 2. Sequential Block (時序邏輯)
always @(posedge clk) begin
    if(!rstn) begin
        for(i=0; i<1024; i=i+1) begin
            llr_raw [i] <= 8'd0;
        end
    end
    else begin
        for(i=0; i<1024; i=i+1) begin
            llr_raw [i] <= llr_raw_n [i];
        end
    end
end

// 3. Combinational Block (組合邏輯)
always @* begin
    // 預設保持原值 (Avoid Latch)
    for(i=0; i<1024; i=i+1) begin
        llr_raw_n [i] = llr_raw [i];
    end

    if(state == LOAD) begin
        for(i=0; i<8; i=i+1) begin
            // 關鍵修改：直接存入切片下來的 8 bits，移除絕對值轉換邏輯
            // idata[(63-(i<<3))-:8] 代表從高位往下切 8 個 bit
            llr_raw_n [llr_idx + i] = idata_r[(63-(i<<3))-:8]; 
        end
    end
end

// soft decode 找最小兩個最小值的 posit (index)
task find_min2;
    input  [7:0] new_val;
    input  [9:0] new_posit;
    input  [7:0] prev_val0, prev_val1;
    input  [9:0] prev_posit0, prev_posit1;
    output [7:0] o_val0, o_val1;
    output [9:0] o_posit0, o_posit1;
    begin
        if (new_val < prev_val0) begin
            o_val0 = new_val;
            o_val1 = prev_val0;
            o_posit0 = new_posit;
            o_posit1 = prev_posit0;
        end
        else if (new_val < prev_val1) begin
            o_val0 = prev_val0;
            o_val1 = new_val;
            o_posit0 = prev_posit0;
            o_posit1 = new_posit;
        end
        else begin
            o_val0 = prev_val0;
            o_val1 = prev_val1;
            o_posit0 = prev_posit0;
            o_posit1 = prev_posit1;
        end
    end
endtask

reg [7:0] min_val    [0:1];
reg [7:0] min_val_n  [0:1];
reg [9:0] min_posit  [0:1];
reg [9:0] min_posit_n[0:1];

always @(posedge clk) begin
    if(!rstn) begin
        for(i=0; i<2; i=i+1) begin
            min_val [i]    <= 128;
            min_posit [i] <= 0;
        end
    end
    else begin
        for(i=0; i<2; i=i+1) begin
            min_val [i]    <= min_val_n [i];
            min_posit [i] <= min_posit_n [i];
        end
    end
end

reg [7:0] val_r0 [0:3];
reg [7:0] val_r1 [0:3];
reg [7:0] val_r2 [0:3];
reg [7:0] val_r3 [0:3];

reg [9:0] posit_r0 [0:3];
reg [9:0] posit_r1 [0:3];
reg [9:0] posit_r2 [0:3];
reg [9:0] posit_r3 [0:3];

always @* begin
    for(i=0; i<2; i=i+1) begin
        min_val_n [i] = min_val [i];
        min_posit_n [i] = min_posit [i];
    end
    case(state)
        SOFT: begin
            min_val_n   [0] = val_r3   [0];
            min_val_n   [1] = val_r3   [1];
            min_posit_n [0] = posit_r3 [0];
            min_posit_n [1] = posit_r3 [1];
        end
    endcase
end   

wire [12:0] soft_idx;
assign  soft_idx = cnt << 2;   // = 4 * cnt

always @* begin
    // default：先清掉 tmp，避免 latch
    for (i = 0; i < 4; i = i + 1) begin
        val_r0[i]   = 0;
        val_r1[i]   = 0;
        val_r2[i]   = 0;
        val_r3[i]   = 0;
        posit_r0[i] = 0;
        posit_r1[i] = 0;
        posit_r2[i] = 0;
        posit_r3[i] = 0;
    end

    case (state)
        SOFT: begin
            if (cnt == 0) begin
                // 第一輪：從最小值無限大 = 128/128 開始，只吃 llr_soft[1], llr_soft[2], llr_soft[3] 
                // 先把 base 設成 128/128
                val_r0[0]   = 8'd128;
                val_r0[1]   = 8'd128;
                posit_r0[0] = 10'd0;
                posit_r0[1] = 10'd0;

                find_min2(llr_soft[1], 10'd1,
                            val_r0[0], val_r0[1],
                            posit_r0[0], posit_r0[1],
                            val_r1[0], val_r1[1],
                            posit_r1[0], posit_r1[1]);

                find_min2(llr_soft[2], 10'd2,
                            val_r1[0], val_r1[1],
                            posit_r1[0], posit_r1[1],
                            val_r2[0], val_r2[1],
                            posit_r2[0], posit_r2[1]);

                find_min2(llr_soft[3], 10'd3,
                            val_r2[0], val_r2[1],
                            posit_r2[0], posit_r2[1],
                            val_r3[0], val_r3[1],
                            posit_r3[0], posit_r3[1]);
            end
            else begin
                // 第二輪以後：從 4 開始，每輪處理 4 個 -> 3+4*15 3+4*63 3+4*255
                // 先用前一輪的 vmin_val[0]/[1] 當開頭
                find_min2(llr_soft[soft_idx + 0], soft_idx + 0,
                            min_val[0], min_val[1],
                            min_posit[0], min_posit[1],
                            val_r0[0], val_r0[1],
                            posit_r0[0], posit_r0[1]);

                find_min2(llr_soft[soft_idx + 1], soft_idx + 1,
                            val_r0[0], val_r0[1],
                            posit_r0[0], posit_r0[1],
                            val_r1[0], val_r1[1],
                            posit_r1[0], posit_r1[1]);

                find_min2(llr_soft[soft_idx + 2], soft_idx + 2,
                            val_r1[0], val_r1[1],
                            posit_r1[0], posit_r1[1],
                            val_r2[0], val_r2[1],
                            posit_r2[0], posit_r2[1]);

                find_min2(llr_soft[soft_idx + 3], soft_idx + 3,
                            val_r2[0], val_r2[1],
                            posit_r2[0], posit_r2[1],
                            val_r3[0], val_r3[1],
                            posit_r3[0], posit_r3[1]);
            end         
        end
    endcase
end

// llr control
reg [1023:0] llr_n;;
always @* begin
    llr_n = llr;
    if (state == LOAD) begin
        llr_n[llr_idx +: 8] = {
            idata_r[7],  idata_r[15], idata_r[23], idata_r[31],
            idata_r[39], idata_r[47], idata_r[55], idata_r[63]
        };
	end else if(state == OUT) llr_n = 0;
end

always @(posedge clk or negedge rstn) begin
    if (!rstn) llr <= 0;
    else if (state == LOAD) llr <= llr_n;
end

// flip bits --> 產生四個 candidate codewords
wire [1023:0] mask0 = (1024'b1 << min_posit[0]);
wire [1023:0] mask1 = (1024'b1 << min_posit[1]);

wire [1023:0] c[0:3];
assign c[0] = llr;                    // 原始 hard decision
assign c[1] = llr ^ mask0;            // 翻第 min_posit[0] 個 bit
assign c[2] = llr ^ mask1;            // 翻第 min_posit[1] 個 bit
assign c[3] = llr ^ (mask0 | mask1);  // 兩個 bit 都翻

reg [1023:0] candidate;
always @(*) begin
    case (cand_cnt)
        2'd0: candidate = c[0];
        2'd1: candidate = c[1];
        2'd2: candidate = c[2];
        2'd3: candidate = c[3];
        default: candidate = 1024'd0;
    endcase
end

// reg [1023:0]

//====================================================================
// hard_decode
//====================================================================


// syn_idx for S1 (m6)
wire [10:0] a_jv_exp [0:8]; // 1 more bit for overflow
assign a_jv_exp[0] = cnt;
assign a_jv_exp[1] = ((a_jv_exp[0] + cnt) >= max_val) ? (a_jv_exp[0] + cnt) - max_val : (a_jv_exp[0] + cnt);
assign a_jv_exp[2] = ((a_jv_exp[1] + cnt) >= max_val) ? (a_jv_exp[1] + cnt) - max_val : (a_jv_exp[1] + cnt);
assign a_jv_exp[3] = ((a_jv_exp[2] + cnt) >= max_val) ? (a_jv_exp[2] + cnt) - max_val : (a_jv_exp[2] + cnt);
assign a_jv_exp[4] = ((a_jv_exp[3] + cnt) >= max_val) ? (a_jv_exp[3] + cnt) - max_val : (a_jv_exp[3] + cnt);
assign a_jv_exp[5] = ((a_jv_exp[4] + cnt) >= max_val) ? (a_jv_exp[4] + cnt) - max_val : (a_jv_exp[4] + cnt);
assign a_jv_exp[6] = ((a_jv_exp[5] + cnt) >= max_val) ? (a_jv_exp[5] + cnt) - max_val : (a_jv_exp[5] + cnt);
assign a_jv_exp[7] = ((a_jv_exp[6] + cnt) >= max_val) ? (a_jv_exp[6] + cnt) - max_val : (a_jv_exp[6] + cnt);

// syndrome
wire [10:0] degree;
assign degree = max_val - cnt;

wire [9:0] a_jv_m6 [0:4];
wire [9:0] a_jv_m8 [0:4];
wire [9:0] a_jv_m10 [0:8];
genvar num;
//m6
generate
    for (num = 0; num < 4; num = num + 1) begin : GEN_MOD_m6_TABLES
        gf6_exp_table MOD_GF_M6 (
            .power_in   (a_jv_exp[num][5:0]),
            .vector_out (a_jv_m6[num])
        );
    end
endgenerate

//m8
generate
    for (num = 0; num < 4; num = num + 1) begin : GEN_MOD_m8_TABLES
        gf8_exp_table MOD_GF_M8 (
            .power_in   (a_jv_exp[num][7:0]),
            .vector_out (a_jv_m8[num])
        );
    end
endgenerate

//m10
generate
    for (num = 0; num < 8; num = num + 1) begin : GEN_MOD_m10_TABLES
        gf10_exp_table MOD_GF_M10 (
            .power_in   (a_jv_exp[num][9:0]),
            .vector_out (a_jv_m10[num])
        );
    end
endgenerate

always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        for (i = 0; i < 8; i = i + 1) syndrome[i] <= 10'd0;
    end else begin
        if (state == SYN) begin
            // hard_decode
            if (mode == 0) begin
                case (code)
                    2'd1: begin
                        if (llr[degree]) begin
                            syndrome[0] <= syndrome[0] ^ a_jv_m6[0];
                            syndrome[1] <= syndrome[1] ^ a_jv_m6[1];
                            syndrome[2] <= syndrome[2] ^ a_jv_m6[2];
                            syndrome[3] <= syndrome[3] ^ a_jv_m6[3];
                        end
                    end

                    2'd2: begin
                        if (llr[degree]) begin
                            syndrome[0] <= syndrome[0] ^ a_jv_m8[0];
                            syndrome[1] <= syndrome[1] ^ a_jv_m8[1];
                            syndrome[2] <= syndrome[2] ^ a_jv_m8[2];
                            syndrome[3] <= syndrome[3] ^ a_jv_m8[3];
                        end
                    end

                    2'd3: begin
                           if (llr[degree]) begin
                            syndrome[0] <= syndrome[0] ^ a_jv_m10[0];
                            syndrome[1] <= syndrome[1] ^ a_jv_m10[1];
                            syndrome[2] <= syndrome[2] ^ a_jv_m10[2];
                            syndrome[3] <= syndrome[3] ^ a_jv_m10[3];
                            syndrome[4] <= syndrome[4] ^ a_jv_m10[4];
                            syndrome[5] <= syndrome[5] ^ a_jv_m10[5];
                            syndrome[6] <= syndrome[6] ^ a_jv_m10[6];
                            syndrome[7] <= syndrome[7] ^ a_jv_m10[7];
                        end
                    end
                endcase
            end 
            // soft_decode
            else begin
                case (code)
                    2'd1: begin
                        if (candidate[degree]) begin
                            syndrome[0] <= syndrome[0] ^ a_jv_m6[0];
                            syndrome[1] <= syndrome[1] ^ a_jv_m6[1];
                            syndrome[2] <= syndrome[2] ^ a_jv_m6[2];
                            syndrome[3] <= syndrome[3] ^ a_jv_m6[3];
                        end
                    end

                    2'd2: begin
                        if (candidate[degree]) begin
                            syndrome[0] <= syndrome[0] ^ a_jv_m8[0];
                            syndrome[1] <= syndrome[1] ^ a_jv_m8[1];
                            syndrome[2] <= syndrome[2] ^ a_jv_m8[2];
                            syndrome[3] <= syndrome[3] ^ a_jv_m8[3];
                        end
                    end

                    2'd3: begin
                           if (candidate[degree]) begin
                            syndrome[0] <= syndrome[0] ^ a_jv_m10[0];
                            syndrome[1] <= syndrome[1] ^ a_jv_m10[1];
                            syndrome[2] <= syndrome[2] ^ a_jv_m10[2];
                            syndrome[3] <= syndrome[3] ^ a_jv_m10[3];
                            syndrome[4] <= syndrome[4] ^ a_jv_m10[4];
                            syndrome[5] <= syndrome[5] ^ a_jv_m10[5];
                            syndrome[6] <= syndrome[6] ^ a_jv_m10[6];
                            syndrome[7] <= syndrome[7] ^ a_jv_m10[7];
                        end
                    end
                endcase
            end
		end else if (state == CHIEN) begin
			for (i = 0; i < 8; i = i + 1) syndrome[i] <= 10'd0;
		end
    end
end

// ============================================================================
// Berlekamp-Massey (as-is, only formatting cleaned)
// ============================================================================

// reg [3:0] mu;
reg [9:0] sigma [0:8][0:8]; // sigma_0, sigma_1...
reg [10:0] d     [0:8];
reg [10:0] l     [0:8];
reg signed [10:0] rho;

// cnt == 0 means going to deal with row mu = 1
wire [10:0] mu;
assign mu = cnt + 10'd1;

// d[mu] * d^-1[rho] * X^(mu-rho) * sigma^(rho)(X)
// d[mu]'s exp
wire [9:0] d_mu_exp_m6;
gf6_log_table U1_D_mu_EXP_m6 (
    .vector_in (d[cnt][5:0]),
    .power_out (d_mu_exp_m6)
);

wire [9:0] d_mu_exp_m8;
gf8_log_table U1_D_mu_EXP_m8 (
    .vector_in (d[cnt][7:0]),
    .power_out (d_mu_exp_m8)
);

wire [9:0] d_mu_exp_m10;
gf10_log_table U1_D_mu_EXP_m10 (
    .vector_in (d[cnt][9:0]),
    .power_out (d_mu_exp_m10)
);

// d[rho]'s exp
wire [9:0] d_rho;
assign d_rho = (rho == -1)? 10'd1: d[rho];

wire [9:0] d_rho_exp_m6;
gf6_log_table U1_D_RHO_EXP_m6 (
    .vector_in (d_rho[5:0]),
    .power_out (d_rho_exp_m6)
);

wire [9:0] d_rho_exp_m8;
gf8_log_table U1_D_RHO_EXP_m8 (
    .vector_in (d_rho[7:0]),
    .power_out (d_rho_exp_m8)
);

wire [9:0] d_rho_exp_m10;
gf10_log_table U1_D_RHO_EXP_m10 (
    .vector_in (d_rho),
    .power_out (d_rho_exp_m10)
);

//determine d_mu_exp is m6 or 8 or 10
reg [9:0] d_mu_exp;
always @(*) begin
    case(code)
        2'd1: d_mu_exp = d_mu_exp_m6;
        2'd2: d_mu_exp = d_mu_exp_m8;
        default: d_mu_exp = d_mu_exp_m10;
    endcase
end

//determine d_mu_exp is m6 or 8 or 10
reg [9:0] d_rho_exp;
always @(*) begin
    case (code)
        2'd1: begin
            d_rho_exp = d_rho_exp_m6;
        end
        2'd2: begin
            d_rho_exp = d_rho_exp_m8;
        end
        default: begin
            d_rho_exp = d_rho_exp_m10;
        end
    endcase
end

// d^-1[rho]'s exp
wire [10:0] d_rho_inverse_exp;
assign d_rho_inverse_exp = (d_rho_exp == 0) ? 0 : (max_val - d_rho_exp);

// d[mu]'s exp + d[rho]_inverse 's exp
reg [10:0] buffer1;
assign buffer1 = (d_mu_exp + d_rho_inverse_exp >= max_val) ? (d_mu_exp + d_rho_inverse_exp - max_val)
                                                   : (d_mu_exp + d_rho_inverse_exp);

// sigma^rho(X) * X^(mu-rho)
// mu - rho
wire [10:0] shift_cnt;
assign shift_cnt = (rho == -1)? cnt + 1 : cnt - rho;

wire [10:0] amount;
assign amount = m_value + 1 - shift_cnt;

reg [10:0] B_coef [0:8];

always @(*) begin
    // 1) 先全部清 0，避免 latch / X
    for (j = 0; j <= 8; j = j + 1) begin
        B_coef[j] = 11'd0;
    end

    // 2) 依 rho 決定怎麼填
    if (rho == -1) begin
        if (shift_cnt <= 8)
            B_coef[shift_cnt] = 11'd1;   // x^(shift_cnt)
    end else begin
        // B_coef[j] = sigma[rho][j-shift_cnt] for j>=shift_cnt
        for (j = 0; j <= 8; j = j + 1) begin
            if (j >= shift_cnt)
                B_coef[j] = sigma[rho][j - shift_cnt];
        end
    end
end



// B(X)[i]'s EXP
wire [9:0] B_coef_exp_m6 [0:3];
generate
    for (num = 0; num < 4; num = num + 1) begin : B_COEF_M6_LOG_TABLE
        gf6_log_table B_EXP_m6 (
            .vector_in (B_coef[num][5:0]),
            .power_out (B_coef_exp_m6[num])
        );
    end
endgenerate

wire [9:0] B_coef_exp_m8 [0:3];
generate
    for (num = 0; num < 4; num = num + 1) begin : B_COEF_M8_LOG_TABLE
        gf8_log_table B_EXP_m8 (
            .vector_in (B_coef[num][7:0]),
            .power_out (B_coef_exp_m8[num])
        );
    end
endgenerate

wire [9:0] B_coef_exp_m10 [0:7];
generate
    for (num = 0; num < 8; num = num + 1) begin : B_COEF_M10_LOG_TABLE
        gf10_log_table B_EXP_m10 (
            .vector_in (B_coef[num][9:0]),
            .power_out (B_coef_exp_m10[num])
        );
    end
endgenerate

reg [10:0] ddXsigma_exp [0:8];
always @(*) begin
    case (code)
        2'd2: begin
            for (i = 0; i <= 8; i = i + 1) begin
                ddXsigma_exp[i] = (buffer1 + B_coef_exp_m8[i] >= max_val) ? (buffer1 + B_coef_exp_m8[i] - max_val)
                                                                : (buffer1 + B_coef_exp_m8[i]);
            end
        end
        2'd3: begin
            for (i = 0; i <= 8; i = i + 1) begin
                ddXsigma_exp[i] = (buffer1 + B_coef_exp_m10[i] >= max_val) ? (buffer1 + B_coef_exp_m10[i] - max_val)
                                                                : (buffer1 + B_coef_exp_m10[i]);
            end
        end
        default: begin
            for (i = 0; i <= 8; i = i + 1) begin
                ddXsigma_exp[i] = (buffer1 + B_coef_exp_m6[i] >= max_val) ? (buffer1 + B_coef_exp_m6[i] - max_val)
                                                                : (buffer1 + B_coef_exp_m6[i]);
            end
        end
    endcase
end

// ddXsigma is a sigma function
//m6
wire [10:0] ddXsigma_m6 [0:8]; // ddXsigma is a sigma function
generate
    for (num = 0; num <= 8; num = num + 1) begin : ddXsigma_m6_COEF_EXP_TABLE
        gf6_exp_table ddXsigma_POW_m6 (
            .power_in   (ddXsigma_exp[num][5:0]),
            .vector_out (ddXsigma_m6[num][9:0])
        );
    end
endgenerate

//m8
wire [10:0] ddXsigma_m8 [0:8]; // ddXsigma is a sigma function
generate
    for (num = 0; num <= 8; num = num + 1) begin : ddXsigma_m8_COEF_EXP_TABLE
        gf8_exp_table ddXsigma_POW_m8 (
            .power_in   (ddXsigma_exp[num][7:0]),
            .vector_out (ddXsigma_m8[num][9:0])
        );
    end
endgenerate

//m10
wire [10:0] ddXsigma_m10 [0:8]; // ddXsigma is a sigma function
generate
    for (num = 0; num <= 8; num = num + 1) begin : ddXsigma_m10_COEF_EXP_TABLE
        gf10_exp_table ddXsigma_POW_m10 (
            .power_in   (ddXsigma_exp[num][9:0]),
            .vector_out (ddXsigma_m10[num][9:0])
        );
    end
endgenerate

// sigma
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        for (j = 0; j <= 8; j = j + 1) begin
            for (i = 0; i <=8; i = i + 1) begin
                sigma[j][i] <= 10'd0;
            end
        end
    end else begin
        if (state == BM_INIT) begin
            sigma[0][0] <= 10'd1;
        end else if (state == BM_UPDATE1) begin
            if (d[cnt] == 10'b0) begin
				for (i = 0; i <=8; i = i + 1) begin
					sigma[mu][i] <= sigma[cnt][i];
				end
            end else begin
                for (i = 0; i <=8; i = i + 1) begin
					if(B_coef[i] != 0) begin
                        case (code)
                            2'd1: begin
                                sigma[mu][i] <= sigma[cnt][i] ^ ddXsigma_m6[i];
                            end
                            2'd2: begin
                                sigma[mu][i] <= sigma[cnt][i] ^ ddXsigma_m8[i];
                            end
                            default: begin
                                sigma[mu][i] <= sigma[cnt][i] ^ ddXsigma_m10[i];
                            end
                        endcase
                        
                    end
					else sigma[mu][i] <= sigma[cnt][i];
                end
            end
        end else if (state == SYN) begin
			for (j = 0; j <= 8; j = j + 1) begin
				for (i = 0; i <=8; i = i + 1) begin
					sigma[j][i] <= 10'd0;
				end
			end
        end
    end
end

// l_mu
// (l[rho] + cnt - rho)
reg [10:0] L_buffer;
always @(*) begin
	//rho = -1, (l[rho] + cnt - rho) = 0 + cnt + 1
	if(rho < 0) begin  
		L_buffer = cnt + 1;
	end else begin
		L_buffer = l[rho] + cnt - rho;
	end
end

//calculate l_mu
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        for (i = 0; i <=8; i = i + 1) l[i] <= 10'd0;
    end else begin
		// INIT: L[-1], L[0] == 0
        if (state == BM_UPDATE1) begin
			if(d[cnt] != 0) begin
				if(cnt == 0) begin
					l[mu] <= 10'd1;
				end else begin
					if (l[cnt] > L_buffer) begin //l[cnt] is bigger
						l[mu] <= l[cnt];
					end else begin
						l[mu] <= L_buffer;
					end
				end
			end else begin
				l[mu] <= l[cnt];
			end
		end else if(state == SYN) begin
			for (i = 0; i <=8; i = i + 1) l[i] <= 10'd0;
		end
    end
end

// d_mu
wire [9:0] d_terms [1:7];
GF_mul U_MUL_DELTA_1 (
	.code(code),
	.a(sigma[mu][1]), 
	.b(syndrome[mu-1]), 
	.product(d_terms[1])
);
GF_mul U_MUL_DELTA_2 (
	.code(code),
	.a(sigma[mu][2]), 
	.b(syndrome[mu-2]), 
	.product(d_terms[2])
);
GF_mul U_MUL_DELTA_3 (
	.code(code),
	.a(sigma[mu][3]), 
	.b(syndrome[mu-3]), 
	.product(d_terms[3])
);
GF_mul U_MUL_DELTA_4 (
	.code(code),
	.a(sigma[mu][4]), 
	.b(syndrome[mu-4]), 
	.product(d_terms[4])
);
GF_mul U_MUL_DELTA_5 (
	.code(code),
	.a(sigma[mu][5]), 
	.b(syndrome[mu-5]), 
	.product(d_terms[5])
);
GF_mul U_MUL_DELTA_6 (
	.code(code),
	.a(sigma[mu][6]), 
	.b(syndrome[mu-6]), 
	.product(d_terms[6])
);
GF_mul U_MUL_DELTA_7 (
	.code(code),
	.a(sigma[mu][7]), 
	.b(syndrome[mu-7]), 
	.product(d_terms[7])
);


always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        for (i = 0; i <= 8; i = i + 1) d[i] <= 10'd0;
    end else begin
        if (state == BM_INIT) begin
            d[0] <= syndrome[0];
        end else if (state == BM_UPDATE2) begin
            // mu = cnt + 1
            if (cnt != 10'd0) begin
                d[mu] <= syndrome[mu] ^ d_terms[1] ^ d_terms[2] ^ d_terms[3] ^ d_terms[4] ^ d_terms[5] ^ d_terms[6] ^ d_terms[7];
            end
		end else if (state == SYN) begin
			for (i = 0; i <= 8; i = i + 1) d[i] <= 10'd0;
		end
    end
end

// always @(posedge clk or negedge rstn) begin
//     if (!rstn) begin
//         for (i = 0; i < 7; i = i + 1) d[i] <= 10'd0;
//     end else begin
//         if (state == BM_INIT) begin
//             d[0] <= syndrome[0];
//         end else if (state == BM_UPDATE2) begin
//             case (cnt)
// 				0: begin
// 					d[mu] <= 0;	
// 				end
// 				1: begin
// 					d[mu] <= 10'b0000_111011;
// 				end
// 				2: begin
// 					d[mu] <= 0;
// 				end
// 				default: begin
// 				end
// 			endcase
//         end
//     end
// end

// rho
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        rho <= -1;
    end else begin
        if (state == BM_UPDATE1) begin
			if (d[cnt] != 10'd0) begin
				rho <= cnt;
			end
		end else if (state == SYN) begin
			rho <= -1;
		end
    end
end

// =========================================================================
// Chien Search Logic
// =========================================================================

reg [9:0] pow_1, pow_2, pow_3, pow_4, pow_5, pow_6, pow_7, pow_8;

always @(*) begin
    pow_1 = (cnt == 0) ? 10'd0 : (max_val - cnt);

    if (pow_1 >= cnt) pow_2 = pow_1 - cnt;
    else              pow_2 = pow_1 + max_val - cnt;

    if (pow_2 >= cnt) pow_3 = pow_2 - cnt;
    else              pow_3 = pow_2 + max_val - cnt;

    if (pow_3 >= cnt) pow_4 = pow_3 - cnt;
    else              pow_4 = pow_3 + max_val - cnt;

    if (pow_4 >= cnt) pow_5 = pow_4 - cnt;
    else              pow_5 = pow_4 + max_val - cnt;

    if (pow_5 >= cnt) pow_6 = pow_5 - cnt;
    else              pow_6 = pow_5 + max_val - cnt;
    
    if (pow_6 >= cnt) pow_7 = pow_6 - cnt;
    else              pow_7 = pow_6 + max_val - cnt;

    if (pow_7 >= cnt) pow_8 = pow_7 - cnt;
    else              pow_8 = pow_7 + max_val - cnt;
end

wire [9:0] term_1, term_2, term_3, term_4, term_5, term_6, term_7, term_8;

GF_mul_mixed U_CHIEN_MUL_1 (
    .code      (code),
    .vector_in (sigma[twice_t][1]),
    .power_in  (pow_1),
    .out       (term_1)
);

GF_mul_mixed U_CHIEN_MUL_2 (
    .code      (code),
    .vector_in (sigma[twice_t][2]),
    .power_in  (pow_2),
    .out       (term_2)
);

GF_mul_mixed U_CHIEN_MUL_3 (
    .code      (code),
    .vector_in (sigma[twice_t][3]),
    .power_in  (pow_3),
    .out       (term_3)
);

GF_mul_mixed U_CHIEN_MUL_4 (
    .code      (code),
    .vector_in (sigma[twice_t][4]),
    .power_in  (pow_4),
    .out       (term_4)
);

GF_mul_mixed U_CHIEN_MUL_5 (
    .code      (code),
    .vector_in (sigma[twice_t][5]),
    .power_in  (pow_5),
    .out       (term_5)
);

GF_mul_mixed U_CHIEN_MUL_6 (
    .code      (code),
    .vector_in (sigma[twice_t][6]),
    .power_in  (pow_6),
    .out       (term_6)
);

GF_mul_mixed U_CHIEN_MUL_7 (
    .code      (code),
    .vector_in (sigma[twice_t][7]),
    .power_in  (pow_7),
    .out       (term_7)
);

GF_mul_mixed U_CHIEN_MUL_8 (
    .code      (code),
    .vector_in (sigma[twice_t][8]),
    .power_in  (pow_8),
    .out       (term_8)
);

wire [9:0] eval_sum;
assign eval_sum = sigma[twice_t][0] ^ term_1 ^ term_2 ^ term_3 ^ term_4 ^ term_5 ^ term_6 ^ term_7 ^ term_8;

// reg [9:0] eval_sum;
// always @(*) begin
//     if(state == CHIEN) eval_sum = sigma[twice_t][0] ^ term_1 ^ term_2 ^ term_3 ^ term_4 ^ term_5 ^ term_6 ^ term_7 ^ term_8;
//     else eval_sum = 10'd0;
// end
// assign eval_sum = sigma[twice_t][0] ^ term_1 ^ term_2 ^ term_3 ^ term_4 ^ term_5 ^ term_6 ^ term_7 ^ term_8;

reg is_root;
always @(*) begin
    is_root = 1'b0;
    if (eval_sum == 10'd0) is_root = 1'b1;
end

//err_cnt: store how many error bits
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
		err_cnt <= 4'd0;
    end else begin
        if (state == CHIEN && is_root) begin
            err_cnt <= err_cnt + 4'd1;
		end else if (state == SYN) begin
			err_cnt <= 4'd0;
		end
    end
end

//is_failed or not
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
		is_failed <= 4'd0;
    end else begin
        if(state == CORRE) begin
            if(err_cnt < max_t) begin
                is_failed[cand_cnt] <= 1'b1;
            end
        end
    end
end

//store ans 
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        for(j = 0; j < 4; j=j+1) begin
            for(i = 0; i < 4; i=i+1) begin
                ans[j][i] <= 10'd0;
            end
        end
    end else begin
        if (state == CHIEN && is_root) begin
            if(mode == 0) ans[0][err_cnt] <= cnt;
            else ans[cand_cnt][err_cnt] <= cnt;
        end 
        else if (state == SYN) begin
            if(mode == 0) begin
                for(i = 0; i < 4; i=i+1) begin
                    ans[0][i] <= 10'd0;
                end
            end
            else begin
                for(i = 0; i < 4; i=i+1) begin
                    ans[cand_cnt][i] <= 10'd0;
                end
            end
        end
    end
end

//====================================================================
//soft decision: correlation calculation
//====================================================================


reg signed [13:0] c_res [0:3];
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        for(i=0; i<4; i=i+1) begin
            c_res[i] <= 14'd0;
        end
        
    end else begin
        if(mode == 1) begin
            if (state == CORRE) begin
                if(cand_cnt == cand_cnt) begin
                    if(!is_failed[cand_cnt]) begin
                        if(max_t == 2) begin
                            if(degree == ans[cand_cnt][0] || degree == ans[cand_cnt][1]) begin
                                if(c[cand_cnt][cnt] == 0) c_res[cand_cnt] <= c_res[cand_cnt] - llr_raw[cnt];    
                                else c_res[cand_cnt] <= c_res[cand_cnt] + llr_raw[cnt];  
                            end else begin
                                if(c[cand_cnt][cnt] == 0) c_res[cand_cnt] <= c_res[cand_cnt] + llr_raw[cnt];    
                                else c_res[cand_cnt] <= c_res[cand_cnt] - llr_raw[cnt];
                            end
                        end else begin //max_t = 4
                            if(degree == ans[cand_cnt][0] || degree == ans[cand_cnt][1] || degree == ans[cand_cnt][2] || degree == ans[cand_cnt][3]) begin
                                if(c[cand_cnt][cnt] == 0) c_res[cand_cnt] <= c_res[cand_cnt] - llr_raw[cnt];    
                                else c_res[0] <= c_res[cand_cnt] + llr_raw[cnt];  
                            end else begin
                                if(c[cand_cnt][cnt] == 0) c_res[cand_cnt] <= c_res[cand_cnt] + llr_raw[cnt];    
                                else c_res[cand_cnt] <= c_res[cand_cnt] - llr_raw[cnt];
                            end
                        end
                    end else begin
                        c_res[cand_cnt] <= 14'd0;
                    end 
                end
            end
        end
    end
end

always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        cor_max_idx <= 2'd0;
    end else begin
        if (state == BUFF1) begin
            for(i=0; i<4; i++) begin
                if(c_res[i] > c_res[cor_max_idx]) cor_max_idx <= i;
            end
        end
    end
end

//total_outputs
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        total_outputs <= 4'd0;
    end else begin
        if (state == BUFF2) begin
            case (cor_max_idx)
                2'd0: total_outputs <= max_t;
                2'd1: total_outputs <= max_t + 1;
                2'd2: total_outputs <= max_t + 1;
                2'd3: total_outputs <= max_t + 2;
                default: total_outputs <= 0;
            endcase
        end else if(state == LOAD)begin
            total_outputs <= 0;
        end
    end
end

always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        ptr1 <= 4'd0;
    end else begin
        if (state == OUT) begin
            case (cor_max_idx)
                2'd1: begin
                    if(ptr2 == 2) ptr1 <= ptr1 + 1;
                    else begin 
                        if(ans[cor_max_idx][ptr1] < 63 - min_posit[0]) ptr1 <= ptr1 + 1;
                    end
                end
                2'd2: begin
                    if(ptr2 == 2) ptr1 <= ptr1 + 1;
                    else begin
                        if(ans[cor_max_idx][ptr1] < 63 - min_posit[1]) ptr1 <= ptr1 + 1;
                    end
                end
                2'd3: begin
                    if(ptr2 == 2) ptr1 <= ptr1 + 1;
                    else begin
                        if(ans[cor_max_idx][ptr1] < 63 - min_posit[0]) ptr1 <= ptr1 + 1;
                    end
                end 
                default: ptr1 <= 4'd0;
            endcase
        end else begin
            
        end
    end
end


always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        ptr2 <= 4'd0;
    end else begin
        if (state == BUFF1) begin
            case (cor_max_idx)
                2'd1: ptr2 <= 0;
                2'd2: ptr2 <= 1;
                2'd3: begin
                    ptr2 <= 0;
                end 
                default: ptr2 <= 4'd0;
            endcase
        end else if (state == OUT) begin
            case (cor_max_idx)
                2'd0: ptr2 <= 2;
                2'd1: begin
                    if(ans[cor_max_idx][ptr1] > 63 - min_posit[0]) ptr2 <= 2;
                end 
                2'd2: begin
                    if(ans[cor_max_idx][ptr1] > 63 - min_posit[1]) ptr2 <= 2;
                end 
                2'd3: begin
                    if(ans[cor_max_idx][ptr1] > 63 - min_posit[0]) begin
                        if(ptr2 != 2) ptr2 <= ptr2 + 1;
                    end
                end 
                default: ptr2 <= 4'd0;
            endcase
        end
    end
end

//====================================================================
// ready_r
//====================================================================
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        ready_r <= 1'b0;
    end else begin
        if (state == LOAD) begin
            case (code)
                2'd1: ready_r <= (cnt == 10'd7  ) ? 1'b0 : 1'b1;
                2'd2: ready_r <= (cnt == 10'd31 ) ? 1'b0 : 1'b1;
                2'd3: ready_r <= (cnt == 10'd127) ? 1'b0 : 1'b1;
                default: begin end
            endcase
        end
    end
end

//====================================================================
// finish_r
//====================================================================
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        finish_r <= 1'b0;
    end else begin
        // if (state == CHIEN && is_root == 1'b1) finish_r <= 1'b1;
        // else                                  finish_r <= 1'b0;
		if(state == OUT) finish_r <= 'b1;
		else finish_r <= 1'b0;
    end
end

//====================================================================
// odata_r
//====================================================================
always @(posedge clk or negedge rstn) begin
    if (!rstn) begin
        odata_r <= 10'd0;
    end else begin
        // if (state == CHIEN && is_root == 1'b1) odata_r <= cnt;
        // else                                  odata_r <= 10'd0;
		if(state == OUT) begin
            if(mode == 0) begin
                if(err_cnt == 0) begin
                    odata_r <= 10'd1023;
                end else begin
                    odata_r <= ans[0][cnt];
                end
            end
            else begin
                if(ptr2 == 2) begin
                    odata_r <= ans[cor_max_idx][ptr1];
                end else begin
                    case (cor_max_idx)
                        2'd0: odata_r <= ans[cor_max_idx][ptr1];
                        2'd1: begin
                            if(ans[cor_max_idx][ptr1] < 63 - min_posit[0]) odata_r <= ans[cor_max_idx][ptr1];
                            else odata_r <= 63 - min_posit[0];
                        end
                        2'd2: begin
                            if(ans[cor_max_idx][ptr1] < 63 - min_posit[1]) odata_r <= ans[cor_max_idx][ptr1];
                            else odata_r <= 63 - min_posit[1];
                        end
                        2'd3: begin
                            if(ans[cor_max_idx][ptr1] < 63 - min_posit[ptr2]) odata_r <= ans[cor_max_idx][ptr1];
                            else odata_r <= 63 - min_posit[ptr2];
                        end
                    endcase
                end
                
            end
        end
		else odata_r <= 10'd0;
    end
end

assign ready  = ready_r;
assign finish = finish_r;
assign odata  = odata_r;

endmodule

