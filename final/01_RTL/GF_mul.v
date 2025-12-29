module GF_mul (
    input  wire [1:0]  code,    // 1: GF(2^6), 2: GF(2^8), 3: GF(2^10)
    input  wire [9:0]  a,       //  A
    input  wire [9:0]  b,       //  B
    output reg  [9:0]  product        // 
);

    // --------------------------------------------------------
    // 1. Log Table 
    // --------------------------------------------------------
    
    wire [9:0] log_a_10, log_b_10;
    // GF(2^10) Log Tables
    gf10_log_table u_log10_a (.vector_in(a), .power_out(log_a_10));
    gf10_log_table u_log10_b (.vector_in(b), .power_out(log_b_10));
    
    wire [9:0] log_a_8,  log_b_8;
    // GF(2^8) Log Tables (8 bits)
    gf8_log_table  u_log8_a  (.vector_in(a[7:0]), .power_out(log_a_8));
    gf8_log_table  u_log8_b  (.vector_in(b[7:0]), .power_out(log_b_8));

    wire [9:0] log_a_6,  log_b_6;
    //  GF(2^6) Log Tables (6 bits)
    gf6_log_table  u_log6_a  (.vector_in(a[5:0]), .power_out(log_a_6));
    gf6_log_table  u_log6_b  (.vector_in(b[5:0]), .power_out(log_b_6));

    // --------------------------------------------------------
    // 2.  (Power Selection)
    // --------------------------------------------------------
    reg [9:0] idx_a, idx_b;
    reg [9:0] modulus; //  (63, 255, 1023)

    always @(*) begin
        case (code)
            2'd1: begin // code 1: GF(2^6)
                idx_a   = {4'd0, log_a_6};
                idx_b   = {4'd0, log_b_6};
                modulus = 10'd63;
            end
            2'd2: begin // code 2: GF(2^8)
                idx_a   = {2'd0, log_a_8};
                idx_b   = {2'd0, log_b_8};
                modulus = 10'd255;
            end
            default: begin // code 3: GF(2^10)
                idx_a   = log_a_10;
                idx_b   = log_b_10;
                modulus = 10'd1023;
            end
        endcase
    end

    // --------------------------------------------------------
    // 3.  (Add & Modulo)
    // --------------------------------------------------------
    wire [10:0] sum_raw;
    wire [9:0]  sum_mod;

    assign sum_raw = idx_a + idx_b;
    
    //  sum_raw  2 * modulus，所以用減法即可
    assign sum_mod = (sum_raw >= modulus) ? (sum_raw - modulus) : sum_raw[9:0];

    // --------------------------------------------------------
    // 4. Exp Table 實例化與反查 (Index -> Vector)
    // --------------------------------------------------------
    wire [9:0] res_10;
    wire [9:0] res_8;
    wire [9:0] res_6;
    // wire [9:0] res;

    // 將算好的 sum_mod 分別送入三個 Exp Table
    // 注意：Exp Table 內部應該要處理好 bit width，這裡只需截取對應位元
    gf10_exp_table u_exp10 (.power_in(sum_mod),      .vector_out(res_10));
    gf8_exp_table  u_exp8  (.power_in(sum_mod[7:0]), .vector_out(res_8));
    gf6_exp_table  u_exp6  (.power_in(sum_mod[5:0]), .vector_out(res_6));
    
    // gf6_exp_table  u_exp6  (.power_in(sum_mod[5:0]), .vector_out(res));

    // --------------------------------------------------------
    // 5. 最終輸出選擇與零值處理 (Output MUX & Zero Check)
    // --------------------------------------------------------
    wire is_zero;
    // 如果任一輸入為 0，則結果必定為 0 (數學上 log(0) 無定義)
    assign is_zero = (a == 0) || (b == 0);

    always @(*) begin
        if (is_zero) begin
            product = 10'd0;
        end else begin
            case (code)
                2'd1:    product = {4'd0, res_6}; // 補 0 輸出
                2'd2:    product = {2'd0, res_8}; // 補 0 輸出
                default: product = res_10;
            endcase
            // product = res;
        end
    end

endmodule

module GF_mul_mixed (
    input  wire [1:0] code,      // 1:GF6, 2:GF8, 3:GF10
    input  wire [9:0] vector_in, // Input A: Vector (sigma) -> Log 
    input  wire [9:0] power_in,  // Input B: Power (alpha^k) -> Log 
    output reg  [9:0] out        // Output: Vector 
);

    // ==========================================
    // Step 1: Log Conversion (只針對 Vector Input)
    // ==========================================
    wire [9:0] log_a_10;
    wire [9:0] log_a_8;
    wire [9:0] log_a_6;

    // 將 vector_in 送進 Log Tables 找出指數
    gf10_log_table u_log10 (.vector_in(vector_in),      .power_out(log_a_10));
    gf8_log_table  u_log8  (.vector_in(vector_in[7:0]), .power_out(log_a_8));
    gf6_log_table  u_log6  (.vector_in(vector_in[5:0]), .power_out(log_a_6));

    // ==========================================
    // Step 2: Select Log_A and Modulus
    // ==========================================
    reg [9:0] log_a_selected;
    reg [9:0] modulus;

    always @(*) begin
        case (code)
            2'd1: begin // GF(2^6)
                log_a_selected = {4'd0, log_a_6};
                modulus        = 10'd63;
            end
            2'd2: begin // GF(2^8)
                log_a_selected = {2'd0, log_a_8};
                modulus        = 10'd255;
            end
            default: begin // GF(2^10)
                log_a_selected = log_a_10;
                modulus        = 10'd1023;
            end
        endcase
    end

    // ==========================================
    // Step 3: Add Powers and Modulo (核心運算)
    // ==========================================
    wire [10:0] sum_raw;
    wire [9:0]  sum_mod;

    // A的指數 (查表得來) + B的指數 (直接輸入)
    assign sum_raw = log_a_selected + power_in;

    // Modulo 運算 (免除法器)
    assign sum_mod = (sum_raw >= modulus) ? (sum_raw - modulus) : sum_raw[9:0];

    // ==========================================
    // Step 4: Exp Conversion (指數轉回數值)
    // ==========================================
    wire [9:0] exp_out_10;
    wire [9:0] exp_out_8;
    wire [9:0] exp_out_6;

    // 將加完的指數送進 Exp Tables
    gf10_exp_table u_exp10 (.power_in(sum_mod),      .vector_out(exp_out_10));
    gf8_exp_table  u_exp8  (.power_in(sum_mod[7:0]), .vector_out(exp_out_8));
    gf6_exp_table  u_exp6  (.power_in(sum_mod[5:0]), .vector_out(exp_out_6));

    // ==========================================
    // Step 5: Final Output Selection & Zero Check
    // ==========================================
    always @(*) begin
        // 關鍵保護：如果 Vector 輸入是 0 (係數為0)，乘積必定為 0
        // (Log表對 0 無定義，算出來的 log_a_selected 無意義，必須強制蓋掉)
        if (vector_in == 10'd0) begin
            out = 10'd0;
        end else begin
            case (code)
                2'd1:    out = {4'd0, exp_out_6}; // 補零輸出
                2'd2:    out = {2'd0, exp_out_8}; // 補零輸出
                default: out = exp_out_10;
            endcase
        end
    end

endmodule