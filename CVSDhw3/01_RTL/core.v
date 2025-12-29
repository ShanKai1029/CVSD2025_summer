module core (                       //Don't modify interface
	input      		i_clk,
	input      		i_rst_n,
	input    	  	i_in_valid,
	input 	[31: 0] i_in_data,

	output			o_in_ready,

	output	[ 7: 0]	o_out_data1,
	output	[ 7: 0]	o_out_data2,
	output	[ 7: 0]	o_out_data3,
	output	[ 7: 0]	o_out_data4,

	output	[11: 0] o_out_addr1,
	output	[11: 0] o_out_addr2,
	output	[11: 0] o_out_addr3,
	output	[11: 0] o_out_addr4,

	output 			o_out_valid1,
	output 			o_out_valid2,
	output 			o_out_valid3,
	output 			o_out_valid4,

	output 			o_exe_finish
);

//input reg
//===============Register=====================
// reg [7:0] image [0:63][0:63];
// reg img_LSB[0:63][0:63];
reg [6:0] ptr_row, ptr_col;
reg [3:0] window_idx;
reg [10:0] Kernal_bar, Stride_bar, Dilation_bar;
reg [1:0] Dilation, Stride;
reg [6:0] row, col;

reg [1:0] load_weight_delay;
reg signed [7:0] weight [0:8];

//convolution stage
reg [2:0] load, load_1, multiple, add;
reg change_flag;

reg signed [7:0] x, y; //CONV center position(first one)

reg CONV_END;

integer i, j, k;
reg [3:0] state;

//output reg
reg         in_ready;

reg  [7:0]  out_data1, out_data2, out_data3, out_data4;
reg  [11:0] out_addr1, out_addr2, out_addr3, out_addr4;
reg         out_valid1, out_valid2, out_valid3, out_valid4;
reg         exe_finish;

assign o_in_ready    = in_ready;

assign o_out_data1   = out_data1;
assign o_out_data2   = out_data2;
assign o_out_data3   = out_data3;
assign o_out_data4   = out_data4;

assign o_out_addr1   = out_addr1;
assign o_out_addr2   = out_addr2;
assign o_out_addr3   = out_addr3;
assign o_out_addr4   = out_addr4;

assign o_out_valid1  = out_valid1;
assign o_out_valid2  = out_valid2;
assign o_out_valid3  = out_valid3;
assign o_out_valid4  = out_valid4;

assign o_exe_finish  = exe_finish;
// ===============End Reg========================
parameter  IDLE      = 4'd0,
           LOAD      = 4'd1,
           SCAN     = 4'd2,
           KSD    = 4'd3,
           LOAD_WEIGHT = 4'd4,
           CONVOLUTION = 4'd5,
           DONE      = 4'd6;

parameter   STARTC  = 11'b00111001011,
            STOP    = 13'b1101011100011 ,
            BAR01   = 11'b00110110011,
            BAR02   = 11'b01100110011,
            BAR03   = 11'b00011001001;

//state control
reg [3:0] state_next;
always @* begin
    case (state)
        IDLE: begin
            if (i_in_valid) 
                state_next = LOAD;
            else 
                state_next = IDLE;
        end
        LOAD: begin
            if(col == 8'd60) state_next = SCAN;
            else state_next = LOAD;
            // if(row == 7'd64) begin
            //     state_next = KSD;
            // end else begin
            //     state_next = LOAD;
            // end
        end
        SCAN: begin
            if(row == 7'd64) begin
                state_next = KSD;
            end else begin
                state_next = LOAD;
            end
        end
        KSD: begin
            state_next = LOAD_WEIGHT;
        end
        LOAD_WEIGHT: begin
            if(load_weight_delay == 2'd2) state_next = CONVOLUTION;
            else state_next = LOAD_WEIGHT;
        end
        CONVOLUTION: begin
            if(Stride == 1) begin
                if(x == 8'sd63 && y == 8'sd60 && add == 4) begin
                    state_next = DONE;
                end else begin
                    state_next = CONVOLUTION;
                end
            end else begin //Stride == 2 
                if(x == 8'sd62 && y == 8'sd60 && add == 4) begin
                    state_next = DONE;
                end else begin
                    state_next = CONVOLUTION;
                end
            end
        end
        default: begin
            state_next = DONE;
        end
    endcase
end

always @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n)
        state <= IDLE;
    else
        state <= state_next;
end

//row, col control
reg [6:0]col_next;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        col <= 0;
    end else begin
        col <= col_next;
    end
end
always @ * begin
    col_next = 0;
    if (state == LOAD && i_in_valid) begin
        if (col == 7'd60) begin
            col_next = 7'd0;
        end else begin
            col_next = col + 7'd4;
        end
    end else begin
        col_next = col;
    end
end

reg [6:0]row_next;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        row <= 0;
    end else begin
        row <= row_next;
    end
end
always @ * begin
    if (state == LOAD && i_in_valid) begin
        if (col == 7'd60) begin
            row_next = row + 7'd1;
        end else begin
            row_next = row;
        end
    end else begin
        row_next = row;
    end
end

//load weight need 3 cycle
always @ (posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        load_weight_delay <= 0;
    end else begin
        if(state == LOAD_WEIGHT && i_in_valid) begin
            if(load_weight_delay == 2'd2) load_weight_delay <= 2'd2;
            else load_weight_delay <= load_weight_delay + 2'd1;
        end
    end
end

//load weight
always @ (posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        for(i = 0; i < 9; i = i + 1) begin
            weight[i] <= 8'd0;
        end
    end else begin
        if(state == LOAD_WEIGHT && i_in_valid) begin
            case (load_weight_delay)
                2'd0: begin
                    weight[0] <= i_in_data[31:24];
                    weight[1] <= i_in_data[23:16];
                    weight[2] <= i_in_data[15:8];
                    weight[3] <= i_in_data[7:0];
                end
                2'd1: begin
                    weight[4] <= i_in_data[31:24];
                    weight[5] <= i_in_data[23:16];
                    weight[6] <= i_in_data[15:8];
                    weight[7] <= i_in_data[7:0];
                end
                2'd2: begin
                    weight[8] <= i_in_data[31:24];
                end
            endcase
        end
    end
end

always @ (posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        in_ready <= 1'b0;
    end else begin
        case (state)
            IDLE: begin
                in_ready <= 1'b0;
            end
            LOAD: begin
                in_ready <= 1'b1;
            end
            SCAN: begin
                in_ready <= 1'b0;
            end
            KSD: begin
                in_ready <= 1'b0;
            end
            LOAD_WEIGHT: begin
                in_ready <= 1'b1;
            end
            CONVOLUTION: begin
                in_ready <= 1'b0;
            end
            DONE: begin
                in_ready <= 1'b0;
            end
        endcase
    end
end

//conv group
wire signed [7:0] x1, x2, x3;
wire signed [7:0] y1, y2, y3, y4, y5, y6, y7, y8;
wire signed [7:0] mount;
assign mount = {6'd0, Dilation};
assign x1 = x - mount;
assign x2 = x;
assign x3 = x + mount;
assign y1 = y - mount;
assign y2 = y - mount + 8'd1;
assign y3 = y - mount + 8'd2;
assign y4 = y - mount + 8'd3;
assign y5 = y - mount + 8'd4;
assign y6 = y - mount + 8'd5;
assign y7 = y - mount + 8'd6;
assign y8 = y - mount + 8'd7;

//load stage: 0, 1, 2, 3 => idle, x1, x2, x3
always @ (posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        load <= 3'd0;
        load_1 <= 3'd0;
        multiple <= 3'd0;
        add <= 3'd0;
        change_flag <= 1'd0;
    end else begin
        if(state == CONVOLUTION) begin
            load_1 <= load;
            multiple <= load_1;
            add <= multiple; 
            if(add == 3'd3) begin
                change_flag <= 1'd1; 
            end else begin
                change_flag <= 1'd0; 
            end
            
            if(change_flag) begin
                load <= 1'b1;
            end else begin
                load <= load + 1'b1;
            end
        end
    end
end

//=====================================================================================================================================================
//region sram(8 banks)
//=====================================================================================================================================================

wire [7:0] sram_Qdata [7:0]; 
reg  [7:0] sram_Ddata [7:0]; 
reg  [8:0] sram_addr  [7:0]; 
reg        wen        [7:0]; 

genvar idx;
generate
    for (idx = 0; idx < 8; idx = idx + 1) begin : SRAM_BANKS_8
        sram_512x8 u_sram_bank (
            .Q   (sram_Qdata[idx]),
            .CLK (i_clk),
            .CEN (1'b0),          
            .WEN (wen[idx]),        
            .A   (sram_addr[idx]),  
            .D   (sram_Ddata[idx])  
        );
    end
endgenerate

// --- 4. 組合邏輯：計算 4 個像素各自要去的 Bank 索引 ---
wire [5:0] col_plus_0;
wire [5:0] col_plus_1;
wire [5:0] col_plus_2;
wire [5:0] col_plus_3;

assign col_plus_0 = col + 6'd0;
assign col_plus_1 = col + 6'd1;
assign col_plus_2 = col + 6'd2;
assign col_plus_3 = col + 6'd3;

wire [2:0] bank_idx_0;
wire [2:0] bank_idx_1;
wire [2:0] bank_idx_2;
wire [2:0] bank_idx_3;

assign bank_idx_0 = col_plus_0[2:0];
assign bank_idx_1 = col_plus_1[2:0];
assign bank_idx_2 = col_plus_2[2:0];
assign bank_idx_3 = col_plus_3[2:0];

wire [8:0] bank_addr_0;
wire [8:0] bank_addr_1;
wire [8:0] bank_addr_2;
wire [8:0] bank_addr_3;

assign bank_addr_0 = {row, col_plus_0[5:3]};
assign bank_addr_1 = {row, col_plus_1[5:3]};
assign bank_addr_2 = {row, col_plus_2[5:3]};
assign bank_addr_3 = {row, col_plus_3[5:3]};

//CONV load data
wire [2:0] bank_conv_idx_0;
wire [2:0] bank_conv_idx_1;
wire [2:0] bank_conv_idx_2;
wire [2:0] bank_conv_idx_3;
wire [2:0] bank_conv_idx_4;
wire [2:0] bank_conv_idx_5;
wire [2:0] bank_conv_idx_6;
wire [2:0] bank_conv_idx_7;

assign bank_conv_idx_0 = y1[2:0];
assign bank_conv_idx_1 = y2[2:0];
assign bank_conv_idx_2 = y3[2:0];
assign bank_conv_idx_3 = y4[2:0];
assign bank_conv_idx_4 = y5[2:0];
assign bank_conv_idx_5 = y6[2:0];
assign bank_conv_idx_6 = y7[2:0];
assign bank_conv_idx_7 = y8[2:0];

reg [8:0] bank_conv_addr_0;
reg [8:0] bank_conv_addr_1;
reg [8:0] bank_conv_addr_2;
reg [8:0] bank_conv_addr_3;
reg [8:0] bank_conv_addr_4;
reg [8:0] bank_conv_addr_5;
reg [8:0] bank_conv_addr_6;
reg [8:0] bank_conv_addr_7;
always @ * begin
    case (load)
        3'd0: begin
            bank_conv_addr_0 = 9'd0;
            bank_conv_addr_1 = 9'd0;
            bank_conv_addr_2 = 9'd0;
            bank_conv_addr_3 = 9'd0;
            bank_conv_addr_4 = 9'd0;
            bank_conv_addr_5 = 9'd0;
            bank_conv_addr_6 = 9'd0;
            bank_conv_addr_7 = 9'd0;
        end
        3'd1: begin
            bank_conv_addr_0 = {x1[6:0], y1[5:3]};
            bank_conv_addr_1 = {x1[6:0], y2[5:3]};
            bank_conv_addr_2 = {x1[6:0], y3[5:3]};
            bank_conv_addr_3 = {x1[6:0], y4[5:3]};
            bank_conv_addr_4 = {x1[6:0], y5[5:3]};
            bank_conv_addr_5 = {x1[6:0], y6[5:3]};
            bank_conv_addr_6 = {x1[6:0], y7[5:3]};
            bank_conv_addr_7 = {x1[6:0], y8[5:3]};
        end
        3'd2: begin
            bank_conv_addr_0 = {x2[6:0], y1[5:3]};
            bank_conv_addr_1 = {x2[6:0], y2[5:3]};
            bank_conv_addr_2 = {x2[6:0], y3[5:3]};
            bank_conv_addr_3 = {x2[6:0], y4[5:3]};
            bank_conv_addr_4 = {x2[6:0], y5[5:3]};
            bank_conv_addr_5 = {x2[6:0], y6[5:3]};
            bank_conv_addr_6 = {x2[6:0], y7[5:3]};
            bank_conv_addr_7 = {x2[6:0], y8[5:3]};
        end
        3'd3: begin
            bank_conv_addr_0 = {x3[6:0], y1[5:3]};
            bank_conv_addr_1 = {x3[6:0], y2[5:3]};
            bank_conv_addr_2 = {x3[6:0], y3[5:3]};
            bank_conv_addr_3 = {x3[6:0], y4[5:3]};
            bank_conv_addr_4 = {x3[6:0], y5[5:3]};
            bank_conv_addr_5 = {x3[6:0], y6[5:3]};
            bank_conv_addr_6 = {x3[6:0], y7[5:3]};
            bank_conv_addr_7 = {x3[6:0], y8[5:3]};
        end
        default: begin
            bank_conv_addr_0 = 9'd0;
            bank_conv_addr_1 = 9'd0;
            bank_conv_addr_2 = 9'd0;
            bank_conv_addr_3 = 9'd0;
            bank_conv_addr_4 = 9'd0;
            bank_conv_addr_5 = 9'd0;
            bank_conv_addr_6 = 9'd0;
            bank_conv_addr_7 = 9'd0;
        end
    endcase
end

always @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        for (j = 0; j < 8; j = j + 1) begin
            wen[j]       <= 1'b1;
            sram_addr[j] <= 9'd0;
            sram_Ddata[j]<= 8'd0;
        end
    end else begin
        for (j = 0; j < 8; j = j + 1) begin
            wen[j] <= 1'b1;
        end
        case (state)
            LOAD: begin
                // 1. 同時致能 4 個 bank 的寫入 (WEN=0)
                wen[bank_idx_0] <= 1'b0;
                wen[bank_idx_1] <= 1'b0;
                wen[bank_idx_2] <= 1'b0;
                wen[bank_idx_3] <= 1'b0;

                // 2. 同時將 4 筆 pixel 資料放到對應 bank 的資料匯流排上
                sram_Ddata[bank_idx_0] <= i_in_data[31:24];
                sram_Ddata[bank_idx_1] <= i_in_data[23:16];
                sram_Ddata[bank_idx_2] <= i_in_data[15:8];
                sram_Ddata[bank_idx_3] <= i_in_data[7:0];

                // 3. 同時設定 4 個 bank 的寫入位址
                sram_addr[bank_idx_0] <= bank_addr_0;
                sram_addr[bank_idx_1] <= bank_addr_1;
                sram_addr[bank_idx_2] <= bank_addr_2;
                sram_addr[bank_idx_3] <= bank_addr_3;
            end // case: LOAD

            CONVOLUTION: begin
                //read only
                for (j = 0; j < 8; j = j + 1) begin
                    wen[j] <= 1'b1;
                end
                
                //load
                sram_addr [bank_conv_idx_0] <= bank_conv_addr_0;
                sram_addr [bank_conv_idx_1] <= bank_conv_addr_1;
                sram_addr [bank_conv_idx_2] <= bank_conv_addr_2;
                sram_addr [bank_conv_idx_3] <= bank_conv_addr_3;
                sram_addr [bank_conv_idx_4] <= bank_conv_addr_4;
                sram_addr [bank_conv_idx_5] <= bank_conv_addr_5;
                sram_addr [bank_conv_idx_6] <= bank_conv_addr_6;
                sram_addr [bank_conv_idx_7] <= bank_conv_addr_7;
            end  
        endcase 
    end // else: not reset
end // always

//endregion
//=====================================================================================================================================================


wire [5:0] col_1, col_2, col_3, col_4;
assign col_1 = col[5:0];
assign col_2 = col[5:0] + 6'd1;
assign col_3 = col[5:0] + 6'd2;
assign col_4 = col[5:0] + 6'd3;

// always @ (posedge i_clk or negedge i_rst_n) begin
//     if (!i_rst_n) begin
//         for(i = 0; i < 64; i = i + 1) begin
//             for(j = 0; j < 64; j = j + 1) begin
//                 img_LSB[i][j] <= 1'b0;
//             end
//         end
//     end else begin
//         if (state == LOAD) begin
//             img_LSB[row[5:0]][col_1] <= i_in_data[24];
//             img_LSB[row[5:0]][col_2] <= i_in_data[16];
//             img_LSB[row[5:0]][col_3] <= i_in_data[8];
//             img_LSB[row[5:0]][col_4] <= i_in_data[0];            
//         end else begin
//             for(i = 0; i < 64; i = i + 1) begin
//                 for(j = 0; j < 64; j = j + 1) begin
//                     img_LSB[i][j] <= img_LSB[i][j];
//                 end
//             end
//         end
//     end
// end

wire [5:0] cur_row;
assign cur_row = row[5:0];
reg [3:0] LSB_cnt[63:0];
reg [63:0] LSB_black;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        for(i = 0; i < 64; i = i + 1) begin
            LSB_cnt[i] <= 4'd0;
        end
        LSB_black <= 64'd0;
    end
    else begin
        if (state == LOAD) begin
            if(i_in_data[24] == LSB_black[col_1]) begin
                if(LSB_cnt[col_1] < 4'd10) LSB_cnt[col_1] <= LSB_cnt[col_1] + 1;
            end
            else begin
                LSB_cnt[col_1] <= 1;
                LSB_black[col_1] <= ~LSB_black[col_1];
            end
            
            if(i_in_data[16] == LSB_black[col_2]) begin
                if(LSB_cnt[col_2] < 4'd10) LSB_cnt[col_2] <= LSB_cnt[col_2] + 1;
            end
            else begin
                LSB_cnt[col_2] <= 1;
                LSB_black[col_2] <= ~LSB_black[col_2];
            end
            
            if(i_in_data[8] == LSB_black[col_3]) begin
                if(LSB_cnt[col_3] < 4'd10) LSB_cnt[col_3] <= LSB_cnt[col_3] + 1;
            end
            else begin
                LSB_cnt[col_3] <= 1;
                LSB_black[col_3] <= ~LSB_black[col_3];
            end
            
            if(i_in_data[0] == LSB_black[col_4]) begin
                if(LSB_cnt[col_4] < 4'd10) LSB_cnt[col_4] <= LSB_cnt[col_4] + 1;
            end
            else begin
                LSB_cnt[col_4] <= 1;
                LSB_black[col_4] <= ~LSB_black[col_4];
            end
        end
        // no need to reset in other states
    end
end

reg [5:0] last_col, last_row;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        last_col <= 0;
        last_row <= 0;
    end
    else begin
        last_col <= col[5:0];
        last_row <= row[5:0];
    end
end

wire LSB_tmp0, LSB_tmp1, LSB_tmp2, LSB_tmp3;
assign LSB_tmp0 = LSB_cnt[last_col] == 4'd10;
assign LSB_tmp1 = LSB_cnt[last_col+1] == 4'd10;
assign LSB_tmp2 = LSB_cnt[last_col+2] == 4'd10;
assign LSB_tmp3 = LSB_cnt[last_col+3] == 4'd10;

reg [5:0] left_bar_cnt;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        left_bar_cnt <= 6'd0;
    end
    else begin
        if (state == LOAD) begin
            if(col_1 == 6'd0) left_bar_cnt <= 6'd0;
            else begin
                if(LSB_tmp0 && LSB_tmp1 && LSB_tmp2 && LSB_tmp3) begin
                    left_bar_cnt <= left_bar_cnt + 4;
                end
                else if(LSB_tmp1 && LSB_tmp2 && LSB_tmp3) begin
                    left_bar_cnt <= 3;
                end
                else if(LSB_tmp2 && LSB_tmp3) begin
                    left_bar_cnt <= 2;
                end
                else if(LSB_tmp3) begin
                    left_bar_cnt <= 1;
                end
                else left_bar_cnt <= 0;
            end
        end
        else left_bar_cnt <= 6'd0;
    end
end

reg [56:0] bar0, bar1, bar2, bar3;
reg [3:0] bar_flag;
always @* begin
    bar_flag = 4'd0;
    bar0 = 57'd0;
    bar1 = 57'd0;
    bar2 = 57'd0;
    bar3 = 57'd0;
    if(last_row >= 4'd9) begin
        if(last_col == 6'd56) begin
            bar0 = LSB_black[56:0];
            bar1 = LSB_black[57:1];
            bar2 = LSB_black[58:2];
            bar3 = LSB_black[59:3];
            if(LSB_cnt[56] == 4'd10 && left_bar_cnt >= 6'd56) bar_flag[0] = 1;
            if(LSB_cnt[56] == 4'd10 && LSB_cnt[57] == 4'd10 && left_bar_cnt >= 6'd55) bar_flag[1] = 1;
            if(LSB_cnt[56] == 4'd10 && LSB_cnt[57] == 4'd10 && LSB_cnt[58] == 4'd10 && left_bar_cnt >= 6'd54) bar_flag[2] = 1;
            if(LSB_cnt[56] == 4'd10 && LSB_cnt[57] == 4'd10 && LSB_cnt[58] == 4'd10 && LSB_cnt[59] == 4'd10 && left_bar_cnt >= 6'd53) bar_flag[3] = 1;
        end
        else if(last_col == 6'd60) begin
            bar0 = LSB_black[60:4];
            bar1 = LSB_black[61:5];
            bar2 = LSB_black[62:6];
            bar3 = LSB_black[63:7];
            if(LSB_cnt[60] == 4'd10 && left_bar_cnt >= 6'd56) bar_flag[0] = 1;
            if(LSB_cnt[60] == 4'd10 && LSB_cnt[61] == 4'd10 && left_bar_cnt >= 6'd55) bar_flag[1] = 1;
            if(LSB_cnt[60] == 4'd10 && LSB_cnt[61] == 4'd10 && LSB_cnt[62] == 4'd10 && left_bar_cnt >= 6'd54) bar_flag[2] = 1;
            if(LSB_cnt[60] == 4'd10 && LSB_cnt[61] == 4'd10 && LSB_cnt[62] == 4'd10 && LSB_cnt[63] == 4'd10 && left_bar_cnt >= 6'd53) bar_flag[3] = 1;
        end
    end
end

//check barcode
// reg [3:0] window_idx_next;
// always @ * begin
//     window_idx_next = 0;
//     if(state == SCAN) begin
//         if(row >= 10) begin
//             if(window_idx <= 4'd7) window_idx_next = window_idx + 1;
//             else window_idx_next = 4'd7;    
//         end else begin
//             window_idx_next = 4'd7;
//         end
//     end
// end

// always @ (posedge i_clk or negedge i_rst_n) begin
//     if(!i_rst_n) begin
//         window_idx <= 0;
//     end else begin
//         window_idx <= window_idx_next;
//     end
// end

// reg [0:56] sliding_window [0:9]; // 57bits in a row, 10 pixels high
// always @ * begin
//     for(i = 0; i < 10; i = i + 1) begin
//         for(j = 0; j < 57; j = j + 1 ) begin
//             sliding_window[i][j] = 0;
//         end
//     end
//     if(state == SCAN) begin
//         if(row >= 10) begin // 10 pixels high
//             for(i = 0; i < 10; i = i + 1) begin
//                 for(j = 0; j < 57; j = j + 1 ) begin
//                     sliding_window[9 - i][j] = img_LSB[row - 1 - i][window_idx + j];
//                 end
//             end
//         end else begin
//             for(i = 0; i < 10; i = i + 1) begin
//                 for(j = 0; j < 57; j = j + 1 ) begin
//                     sliding_window[i][j] = 0;
//                 end
//             end
//         end
//     end
// end

// //store sliding_window pattern
// always @ (posedge i_clk or negedge i_rst_n) begin
//     if(!i_rst_n) begin
//         Kernal_bar <= 11'd0;
//         Stride_bar <= 11'd0;
//         Dilation_bar <= 11'd0;
//     end else begin
//         if(state == SCAN) begin
//             if(row >= 10) begin // 10 pixels high
//                 if(sliding_window[9][0:10] == STARTC && sliding_window[9][44:56] == STOP) begin
//                     if( (sliding_window[8] == sliding_window[9]) & 
//                         (sliding_window[7] == sliding_window[9]) & 
//                         (sliding_window[6] == sliding_window[9]) & 
//                         (sliding_window[5] == sliding_window[9]) & 
//                         (sliding_window[4] == sliding_window[9]) & 
//                         (sliding_window[3] == sliding_window[9]) & 
//                         (sliding_window[2] == sliding_window[9]) & 
//                         (sliding_window[1] == sliding_window[9]) & 
//                         (sliding_window[0] == sliding_window[9]) ) begin
//                         Kernal_bar <= sliding_window[9][11:21];
//                         Stride_bar <= sliding_window[9][22:32];
//                         Dilation_bar <= sliding_window[9][33:43];
//                     end else begin
//                         Kernal_bar <= Kernal_bar;
//                         Stride_bar <= Stride_bar;
//                         Dilation_bar <= Dilation_bar;
//                     end
//                 end else begin
//                     Kernal_bar <= Kernal_bar;
//                     Stride_bar <= Stride_bar;
//                     Dilation_bar <= Dilation_bar;
//                 end
//             end
//         end else begin
//             Kernal_bar <= Kernal_bar;
//             Stride_bar <= Stride_bar;
//             Dilation_bar <= Dilation_bar;
//         end
//     end
// end

always @ (posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        Kernal_bar <= 11'd0;
        Stride_bar <= 11'd0;
        Dilation_bar <= 11'd0;
    end else begin
        if((state == LOAD || state == SCAN) && bar_flag != 0) begin
            if(bar_flag[0] == 1) begin
                if(bar0[10:0] == STARTC && bar0[56:44] == STOP) begin
                    Kernal_bar <= bar0[21:11];
                    Stride_bar <= bar0[32:22];
                    Dilation_bar <= bar0[43:33];
                end
            end else if(bar_flag[1] == 1) begin
                if(bar1[10:0] == STARTC && bar1[56:44] == STOP) begin
                    Kernal_bar <= bar1[21:11];
                    Stride_bar <= bar1[32:22];
                    Dilation_bar <= bar1[43:33];
                end
            end else if(bar_flag[2] == 1) begin
                if(bar2[10:0] == STARTC && bar2[56:44] == STOP) begin
                    Kernal_bar <= bar2[21:11];
                    Stride_bar <= bar2[32:22];
                    Dilation_bar <= bar2[43:33];
                end
            end else if(bar_flag[3] == 1) begin
                if(bar3[10:0] == STARTC && bar3[56:44] == STOP) begin
                    Kernal_bar <= bar3[21:11];
                    Stride_bar <= bar3[32:22];
                    Dilation_bar <= bar3[43:33];
                end
            end
        end
    end
end

//store S, D
always @ (posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        Dilation <= 2'd0;
        Stride   <= 2'd0;
    end else begin
        if(Dilation_bar == BAR01) Dilation <= 2'd1;
        else if(Dilation_bar == BAR02) Dilation <= 2'd2;
        else Dilation <= 2'd0;

        if(Stride_bar == BAR01) Stride <= 2'd1;
        else if(Stride_bar == BAR02) Stride <= 2'd2;
        else Stride <= 2'd0;
    end
end

//region center of convolution kernel
always @ (posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        y <= 8'd0;
        x <= 8'd0;
    end else begin
        if(state == CONVOLUTION && change_flag) begin
            if(Stride == 2'd1) begin
                if(y == 8'd60) begin
                    y <= 8'd0;
                    x <= x + 8'd1;
                end else begin
                    y <= y + 8'd4;
                end
            end else if (Stride == 2'd2) begin
                if(y == 8'd60) begin
                    y <= 8'd0;
                    x <= x + 8'd2;
                end else begin
                    y <= y + 8'd4;
                end
            end
        end
    end
end
//endregion=================================

reg signed [16:0] mul0_0, mul0_1, mul0_2;
reg signed [16:0] mul1_0, mul1_1, mul1_2;
reg signed [16:0] mul2_0, mul2_1, mul2_2;
reg signed [16:0] mul3_0, mul3_1, mul3_2;
wire signed [8:0] sram_num1;
wire signed [8:0] sram_num2;
wire signed [8:0] sram_num3;
wire signed [8:0] sram_num4;
wire signed [8:0] sram_num5;
wire signed [8:0] sram_num6;
wire signed [8:0] sram_num7;
wire signed [8:0] sram_num8;

assign sram_num1 = {1'd0, sram_Qdata[y1[2:0]]};
assign sram_num2 = {1'd0, sram_Qdata[y2[2:0]]};
assign sram_num3 = {1'd0, sram_Qdata[y3[2:0]]};
assign sram_num4 = {1'd0, sram_Qdata[y4[2:0]]};
assign sram_num5 = {1'd0, sram_Qdata[y5[2:0]]};
assign sram_num6 = {1'd0, sram_Qdata[y6[2:0]]};
assign sram_num7 = {1'd0, sram_Qdata[y7[2:0]]};
assign sram_num8 = {1'd0, sram_Qdata[y8[2:0]]};
always @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        mul0_0 <= 17'd0; mul0_1 <= 17'd0; mul0_2 <= 17'd0;
        mul1_0 <= 17'd0; mul1_1 <= 17'd0; mul1_2 <= 17'd0;
        mul2_0 <= 17'd0; mul2_1 <= 17'd0; mul2_2 <= 17'd0;
        mul3_0 <= 17'd0; mul3_1 <= 17'd0; mul3_2 <= 17'd0;
    end else begin
        if(state == CONVOLUTION) begin
            case (multiple)
                3'd1: begin
                    if(x1 < 9'sd0 || x1 > 9'sd63) begin
                        mul0_0 <= 17'd0;
                        mul0_1 <= 17'd0;
                        mul0_2 <= 17'd0;
                        mul1_0 <= 17'd0;
                        mul1_1 <= 17'd0;
                        mul1_2 <= 17'd0;
                        mul2_0 <= 17'd0;
                        mul2_1 <= 17'd0;
                        mul2_2 <= 17'd0;
                        mul3_0 <= 17'd0;
                        mul3_1 <= 17'd0;
                        mul3_2 <= 17'd0;
                    end else begin
                        if(Dilation == 1) begin
                            if(y1 < 9'sd0 || y1 > 9'sd63) begin
                                mul0_0 <= 17'd0;
                            end else begin
                                mul0_0 <= sram_num1 * weight[0];
                            end
                            
                            if(y2 < 9'sd0 || y2 > 9'sd63) begin
                                mul0_1 <= 17'd0;
                                mul1_0 <= 17'd0;
                            end else begin
                                mul0_1 <= sram_num2 * weight[1];
                                mul1_0 <= sram_num2 * weight[0];
                            end

                            if(y3 < 9'sd0 || y3 > 9'sd63) begin
                                mul0_2 <= 17'd0;
                                mul1_1 <= 17'd0;
                                mul2_0 <= 17'd0;
                            end else begin
                                mul0_2 <= sram_num3 * weight[2];
                                mul1_1 <= sram_num3 * weight[1];
                                mul2_0 <= sram_num3 * weight[0];
                            end

                            if(y4 < 9'sd0 || y4 > 9'sd63) begin
                                mul1_2 <= 17'd0;
                                mul2_1 <= 17'd0;
                                mul3_0 <= 17'd0;
                            end else begin
                                mul1_2 <= sram_num4 * weight[2];
                                mul2_1 <= sram_num4 * weight[1];
                                mul3_0 <= sram_num4 * weight[0];
                            end

                            if(y5 < 9'sd0 || y5 > 9'sd63) begin
                                mul2_2 <= 17'd0;
                                mul3_1 <= 17'd0;
                            end else begin
                                mul2_2 <= sram_num5 * weight[2];
                                mul3_1 <= sram_num5 * weight[1];
                            end

                            if(y6 < 9'sd0 || y6 > 9'sd63) begin
                                mul3_2 <= 17'd0;
                            end else begin
                                mul3_2 <= sram_num6 * weight[2];
                            end
                        end
                        //(D, S) = (2, 1)
                        else if(Dilation == 2) begin
                            if(y1 < 9'sd0 || y1 > 9'sd63) begin
                                mul0_0 <= 17'd0;
                            end else begin
                                mul0_0 <= sram_num1 * weight[0];
                            end
                            
                            if(y2 < 9'sd0 || y2 > 9'sd63) begin
                                mul1_0 <= 17'd0;
                            end else begin
                                mul1_0 <= sram_num2 * weight[0];
                            end

                            if(y3 < 9'sd0 || y3 > 9'sd63) begin
                                mul0_1 <= 17'd0;
                                mul2_0 <= 17'd0;
                            end else begin
                                mul0_1 <= sram_num3 * weight[1];
                                mul2_0 <= sram_num3 * weight[0];
                            end

                            if(y4 < 9'sd0 || y4 > 9'sd63) begin
                                mul1_1 <= 17'd0;
                                mul3_0 <= 17'd0;
                            end else begin
                                mul1_1 <= sram_num4 * weight[1];
                                mul3_0 <= sram_num4 * weight[0];
                            end

                            if(y5 < 9'sd0 || y5 > 9'sd63) begin
                                mul0_2 <= 17'd0;
                                mul2_1 <= 17'd0;
                            end else begin
                                mul0_2 <= sram_num5 * weight[2];
                                mul2_1 <= sram_num5 * weight[1];
                            end

                            if(y6 < 9'sd0 || y6 > 9'sd63) begin
                                mul1_2 <= 17'd0;
                                mul3_1 <= 17'd0;
                            end else begin
                                mul1_2 <= sram_num6 * weight[2];
                                mul3_1 <= sram_num6 * weight[1];
                            end

                            if(y7 < 9'sd0 || y7 > 9'sd63) begin
                                mul2_2 <= 17'd0;
                            end else begin
                                mul2_2 <= sram_num7 * weight[2];
                            end
                            
                            if(y8 < 9'sd0 || y8 > 9'sd63) begin
                                mul3_2 <= 17'd0;
                            end else begin
                                mul3_2 <= sram_num8 * weight[2];
                            end
                        end
                        // else if(Dilation == 1 && Stride == 2) begin
                        //     if(y1 < 9'sd0 || y1 > 9'sd63) begin
                        //         mul0_0 <= 17'd0;
                        //     end else begin
                        //         mul0_0 <= sram_num1 * weight[0];
                        //     end
                            
                        //     if(y2 < 9'sd0 || y2 > 9'sd63) begin
                        //         mul0_1 <= 17'd0;
                        //     end else begin
                        //         mul0_1 <= sram_num2 * weight[1];
                        //     end

                        //     if(y3 < 9'sd0 || y3 > 9'sd63) begin
                        //         mul0_2 <= 17'd0;
                        //         mul1_0 <= 17'd0;
                        //     end else begin
                        //         mul0_2 <= sram_num3 * weight[2];
                        //         mul1_0 <= sram_num3 * weight[0];
                        //     end

                        //     if(y4 < 9'sd0 || y4 > 9'sd63) begin
                        //         mul1_1 <= 17'd0;
                        //     end else begin
                        //         mul1_1 <= sram_num4 * weight[1];
                        //     end

                        //     if(y5 < 9'sd0 || y5 > 9'sd63) begin
                        //         mul1_2 <= 17'd0;
                        //     end else begin
                        //         mul1_2 <= sram_num5 * weight[2];
                        //     end
                        // end
                    end
                end
                3'd2: begin
                    if(x2 < 9'sd0 || x2 > 9'sd63) begin
                        mul0_0 <= 17'd0;
                        mul0_1 <= 17'd0;
                        mul0_2 <= 17'd0;
                        mul1_0 <= 17'd0;
                        mul1_1 <= 17'd0;
                        mul1_2 <= 17'd0;
                        mul2_0 <= 17'd0;
                        mul2_1 <= 17'd0;
                        mul2_2 <= 17'd0;
                        mul3_0 <= 17'd0;
                        mul3_1 <= 17'd0;
                        mul3_2 <= 17'd0;
                    end else begin
                        if(Dilation == 1) begin
                            if(y1 < 9'sd0 || y1 > 9'sd63) begin
                                mul0_0 <= 17'd0;
                            end else begin
                                mul0_0 <= sram_num1 * weight[3];
                            end
                            
                            if(y2 < 9'sd0 || y2 > 9'sd63) begin
                                mul0_1 <= 17'd0;
                                mul1_0 <= 17'd0;
                            end else begin
                                mul0_1 <= sram_num2 * weight[4];
                                mul1_0 <= sram_num2 * weight[3];
                            end

                            if(y3 < 9'sd0 || y3 > 9'sd63) begin
                                mul0_2 <= 17'd0;
                                mul1_1 <= 17'd0;
                                mul2_0 <= 17'd0;
                            end else begin
                                mul0_2 <= sram_num3 * weight[5];
                                mul1_1 <= sram_num3 * weight[4];
                                mul2_0 <= sram_num3 * weight[3];
                            end

                            if(y4 < 9'sd0 || y4 > 9'sd63) begin
                                mul1_2 <= 17'd0;
                                mul2_1 <= 17'd0;
                                mul3_0 <= 17'd0;
                            end else begin
                                mul1_2 <= sram_num4 * weight[5];
                                mul2_1 <= sram_num4 * weight[4];
                                mul3_0 <= sram_num4 * weight[3];
                            end

                            if(y5 < 9'sd0 || y5 > 9'sd63) begin
                                mul2_2 <= 17'd0;
                                mul3_1 <= 17'd0;
                            end else begin
                                mul2_2 <= sram_num5 * weight[5];
                                mul3_1 <= sram_num5 * weight[4];
                            end

                            if(y6 < 9'sd0 || y6 > 9'sd63) begin
                                mul3_2 <= 17'd0;
                            end else begin
                                mul3_2 <= sram_num6 * weight[5];
                            end
                        end
                        else if(Dilation == 2)begin
                            if(y1 < 9'sd0 || y1 > 9'sd63) begin
                                mul0_0 <= 17'd0;
                            end else begin
                                mul0_0 <= sram_num1 * weight[3];
                            end
                            
                            if(y2 < 9'sd0 || y2 > 9'sd63) begin
                                mul1_0 <= 17'd0;
                            end else begin
                                mul1_0 <= sram_num2 * weight[3];
                            end

                            if(y3 < 9'sd0 || y3 > 9'sd63) begin
                                mul0_1 <= 17'd0;
                                mul2_0 <= 17'd0;
                            end else begin
                                mul0_1 <= sram_num3 * weight[4];
                                mul2_0 <= sram_num3 * weight[3];
                            end

                            if(y4 < 9'sd0 || y4 > 9'sd63) begin
                                mul1_1 <= 17'd0;
                                mul3_0 <= 17'd0;
                            end else begin
                                mul1_1 <= sram_num4 * weight[4];
                                mul3_0 <= sram_num4 * weight[3];
                            end

                            if(y5 < 9'sd0 || y5 > 9'sd63) begin
                                mul0_2 <= 17'd0;
                                mul2_1 <= 17'd0;
                            end else begin
                                mul0_2 <= sram_num5 * weight[5];
                                mul2_1 <= sram_num5 * weight[4];
                            end

                            if(y6 < 9'sd0 || y6 > 9'sd63) begin
                                mul1_2 <= 17'd0;
                                mul3_1 <= 17'd0;
                            end else begin
                                mul1_2 <= sram_num6 * weight[5];
                                mul3_1 <= sram_num6 * weight[4];
                            end

                            if(y7 < 9'sd0 || y7 > 9'sd63) begin
                                mul2_2 <= 17'd0;
                            end else begin
                                mul2_2 <= sram_num7 * weight[5];
                            end
                            
                            if(y8 < 9'sd0 || y8 > 9'sd63) begin
                                mul3_2 <= 17'd0;
                            end else begin
                                mul3_2 <= sram_num8 * weight[5];
                            end
                        end
                        // else if(Dilation == 1 && Stride == 2) begin
                        //     if(y1 < 9'sd0 || y1 > 9'sd63) begin
                        //         mul0_0 <= 17'd0;
                        //     end else begin
                        //         mul0_0 <= sram_num1 * weight[3];
                        //     end
                            
                        //     if(y2 < 9'sd0 || y2 > 9'sd63) begin
                        //         mul0_1 <= 17'd0;
                        //     end else begin
                        //         mul0_1 <= sram_num2 * weight[4];
                        //     end

                        //     if(y3 < 9'sd0 || y3 > 9'sd63) begin
                        //         mul0_2 <= 17'd0;
                        //         mul1_0 <= 17'd0;
                        //     end else begin
                        //         mul0_2 <= sram_num3 * weight[5];
                        //         mul1_0 <= sram_num3 * weight[3];
                        //     end

                        //     if(y4 < 9'sd0 || y4 > 9'sd63) begin
                        //         mul1_1 <= 17'd0;
                        //     end else begin
                        //         mul1_1 <= sram_num4 * weight[4];
                        //     end

                        //     if(y5 < 9'sd0 || y5 > 9'sd63) begin
                        //         mul1_2 <= 17'd0;
                        //     end else begin
                        //         mul1_2 <= sram_num5 * weight[5];
                        //     end
                        // end
                    end
                end
                3'd3: begin
                    if(x3 < 9'sd0 || x3 > 9'sd63) begin
                        mul0_0 <= 17'd0;
                        mul0_1 <= 17'd0;
                        mul0_2 <= 17'd0;
                        mul1_0 <= 17'd0;
                        mul1_1 <= 17'd0;
                        mul1_2 <= 17'd0;
                        mul2_0 <= 17'd0;
                        mul2_1 <= 17'd0;
                        mul2_2 <= 17'd0;
                        mul3_0 <= 17'd0;
                        mul3_1 <= 17'd0;
                        mul3_2 <= 17'd0;
                    end else begin
                        if(Dilation == 1 ) begin
                            if(y1 < 9'sd0 || y1 > 9'sd63) begin
                                mul0_0 <= 17'd0;
                            end else begin
                                mul0_0 <= sram_num1 * weight[6];
                            end
                            
                            if(y2 < 9'sd0 || y2 > 9'sd63) begin
                                mul0_1 <= 17'd0;
                                mul1_0 <= 17'd0;
                            end else begin
                                mul0_1 <= sram_num2 * weight[7];
                                mul1_0 <= sram_num2 * weight[6];
                            end

                            if(y3 < 9'sd0 || y3 > 9'sd63) begin
                                mul0_2 <= 17'd0;
                                mul1_1 <= 17'd0;
                                mul2_0 <= 17'd0;
                            end else begin
                                mul0_2 <= sram_num3 * weight[8];
                                mul1_1 <= sram_num3 * weight[7];
                                mul2_0 <= sram_num3 * weight[6];
                            end

                            if(y4 < 9'sd0 || y4 > 9'sd63) begin
                                mul1_2 <= 17'd0;
                                mul2_1 <= 17'd0;
                                mul3_0 <= 17'd0;
                            end else begin
                                mul1_2 <= sram_num4 * weight[8];
                                mul2_1 <= sram_num4 * weight[7];
                                mul3_0 <= sram_num4 * weight[6];
                            end

                            if(y5 < 9'sd0 || y5 > 9'sd63) begin
                                mul2_2 <= 17'd0;
                                mul3_1 <= 17'd0;
                            end else begin
                                mul2_2 <= sram_num5 * weight[8];
                                mul3_1 <= sram_num5 * weight[7];
                            end

                            if(y6 < 9'sd0 || y6 > 9'sd63) begin
                                mul3_2 <= 17'd0;
                            end else begin
                                mul3_2 <= sram_num6 * weight[8];
                            end
                        end
                        else if(Dilation == 2 )begin
                            if(y1 < 9'sd0 || y1 > 9'sd63) begin
                                mul0_0 <= 17'd0;
                            end else begin
                                mul0_0 <= sram_num1 * weight[6];
                            end
                            
                            if(y2 < 9'sd0 || y2 > 9'sd63) begin
                                mul1_0 <= 17'd0;
                            end else begin
                                mul1_0 <= sram_num2 * weight[6];
                            end

                            if(y3 < 9'sd0 || y3 > 9'sd63) begin
                                mul0_1 <= 17'd0;
                                mul2_0 <= 17'd0;
                            end else begin
                                mul0_1 <= sram_num3 * weight[7];
                                mul2_0 <= sram_num3 * weight[6];
                            end

                            if(y4 < 9'sd0 || y4 > 9'sd63) begin
                                mul1_1 <= 17'd0;
                                mul3_0 <= 17'd0;
                            end else begin
                                mul1_1 <= sram_num4 * weight[7];
                                mul3_0 <= sram_num4 * weight[6];
                            end

                            if(y5 < 9'sd0 || y5 > 9'sd63) begin
                                mul0_2 <= 17'd0;
                                mul2_1 <= 17'd0;
                            end else begin
                                mul0_2 <= sram_num5 * weight[8];
                                mul2_1 <= sram_num5 * weight[7];
                            end

                            if(y6 < 9'sd0 || y6 > 9'sd63) begin
                                mul1_2 <= 17'd0;
                                mul3_1 <= 17'd0;
                            end else begin
                                mul1_2 <= sram_num6 * weight[8];
                                mul3_1 <= sram_num6 * weight[7];
                            end

                            if(y7 < 9'sd0 || y7 > 9'sd63) begin
                                mul2_2 <= 17'd0;
                            end else begin
                                mul2_2 <= sram_num7 * weight[8];
                            end
                            
                            if(y8 < 9'sd0 || y8 > 9'sd63) begin
                                mul3_2 <= 17'd0;
                            end else begin
                                mul3_2 <= sram_num8 * weight[8];
                            end
                        end
                        // else if(Dilation == 1 && Stride == 2) begin
                        //     if(y1 < 9'sd0 || y1 > 9'sd63) begin
                        //         mul0_0 <= 17'd0;
                        //     end else begin
                        //         mul0_0 <= sram_num1 * weight[6];
                        //     end
                            
                        //     if(y2 < 9'sd0 || y2 > 9'sd63) begin
                        //         mul0_1 <= 17'd0;
                        //     end else begin
                        //         mul0_1 <= sram_num2 * weight[7];
                        //     end

                        //     if(y3 < 9'sd0 || y3 > 9'sd63) begin
                        //         mul0_2 <= 17'd0;
                        //         mul1_0 <= 17'd0;
                        //     end else begin
                        //         mul0_2 <= sram_num3 * weight[8];
                        //         mul1_0 <= sram_num3 * weight[6];
                        //     end

                        //     if(y4 < 9'sd0 || y4 > 9'sd63) begin
                        //         mul1_1 <= 17'd0;
                        //     end else begin
                        //         mul1_1 <= sram_num4 * weight[7];
                        //     end

                        //     if(y5 < 9'sd0 || y5 > 9'sd63) begin
                        //         mul1_2 <= 17'd0;
                        //     end else begin
                        //         mul1_2 <= sram_num5 * weight[8];
                        //     end
                        // end
                    end
                end
            endcase
        end
    end
end

reg signed [20:0] result [0:3];
wire signed [20:0] buffer0, buffer1, buffer2, buffer3;
assign buffer0 = mul0_0 + mul0_1 + mul0_2;
assign buffer1 = mul1_0 + mul1_1 + mul1_2;
assign buffer2 = mul2_0 + mul2_1 + mul2_2;
assign buffer3 = mul3_0 + mul3_1 + mul3_2;

always @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        for(i = 0; i < 4; i = i + 1) begin
            result[i] <= 21'b0; 
        end
    end else begin
        if(state == CONVOLUTION) begin
            if(add == 3'd1) begin
                result[0] <= buffer0;
                result[1] <= buffer1;
                result[2] <= buffer2;
                result[3] <= buffer3;
            end else if (add == 3'd2 || add == 3'd3)begin
                result[0] <= result[0] + buffer0;
                result[1] <= result[1] + buffer1;
                result[2] <= result[2] + buffer2;
                result[3] <= result[3] + buffer3;
            end 
            else begin //
                for(i = 0; i < 4; i = i + 1) begin
                    result[i] <= 21'b0; 
                end
            end
        end
    end
end

wire signed [20:0] Rounded_result [0:3];
assign Rounded_result[0] = (result[0] + 21'sd64) >>> 7;
assign Rounded_result[1] = (result[1] + 21'sd64) >>> 7;
assign Rounded_result[2] = (result[2] + 21'sd64) >>> 7;
assign Rounded_result[3] = (result[3] + 21'sd64) >>> 7;

reg [7:0] final_result [0:3];
always @ * begin
    for(i = 0; i < 4; i = i + 1) begin
        if(Rounded_result[i] < 21'sd0) final_result[i] = 8'd0;
        else if(Rounded_result[i] > 21'sd255) final_result[i] = 8'd255;
        else final_result[i] = Rounded_result[i][7:0];
    end
end

//endregion
wire [7:0] y_out_1;
wire [7:0] y_out_2;
wire [7:0] y_out_3;
wire [7:0] y_out_4;
assign y_out_1 = y;
assign y_out_2 = y + 8'd1;
assign y_out_3 = y + 8'd2;
assign y_out_4 = y + 8'd3;

//out_put
always @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        out_data1  <= 8'd0;
        out_data2  <= 8'd0;
        out_data3  <= 8'd0;
        out_data4  <= 8'd0;

        out_addr1  <= 12'd0;
        out_addr2  <= 12'd0;
        out_addr3  <= 12'd0;
        out_addr4  <= 12'd0;

        out_valid1 <= 1'b0;
        out_valid2 <= 1'b0;
        out_valid3 <= 1'b0;
        out_valid4 <= 1'b0;
    end else begin
        if(state == KSD) begin //K, S, D
            out_valid1 <= 1'b1;
            out_valid2 <= 1'b1;
            out_valid3 <= 1'b1;
            if(Kernal_bar == BAR03) begin
                if(Stride_bar == BAR01) begin
                    if(Dilation_bar == BAR01) begin //(3, 1, 1)
                        out_data1 <= 8'd3;
                        out_data2 <= 8'd1;
                        out_data3 <= 8'd1;
                    end else if(Dilation_bar == BAR02) begin // (3, 1, 2)
                        out_data1 <= 8'd3;
                        out_data2 <= 8'd1;
                        out_data3 <= 8'd2;
                    end else begin // invalid
                        out_data1 <= 8'd0;
                        out_data2 <= 8'd0;
                        out_data3 <= 8'd0;
                    end
                end else if(Stride_bar == BAR02) begin 
                    if(Dilation_bar == BAR01) begin // (3, 2, 1)
                        out_data1 <= 8'd3;
                        out_data2 <= 8'd2;
                        out_data3 <= 8'd1;
                    end else if(Dilation_bar == BAR02) begin // (3, 2, 2)
                        out_data1 <= 8'd3;
                        out_data2 <= 8'd2;
                        out_data3 <= 8'd2;
                    end else begin // invalid
                        out_data1 <= 8'd0;
                        out_data2 <= 8'd0;
                        out_data3 <= 8'd0;
                    end
                end else begin // invalid
                    out_data1 <= 8'd0;
                    out_data2 <= 8'd0;
                    out_data3 <= 8'd0;
                end
            end else begin // invalid
                out_data1 <= 8'd0;
                out_data2 <= 8'd0;
                out_data3 <= 8'd0;
            end
        end else if(state == CONVOLUTION) begin
            if(add == 4) begin
                if(Stride == 1) begin
                    out_valid1 <= 1'b1;
                    out_valid2 <= 1'b1;
                    out_valid3 <= 1'b1;
                    out_valid4 <= 1'b1;

                    out_data1  <= final_result[0];
                    out_data2  <= final_result[1];
                    out_data3  <= final_result[2];
                    out_data4  <= final_result[3];

                    out_addr1  <= {x[5:0], y_out_1[5:0]};
                    out_addr2  <= {x[5:0], y_out_2[5:0]};
                    out_addr3  <= {x[5:0], y_out_3[5:0]};
                    out_addr4  <= {x[5:0], y_out_4[5:0]};
                end else begin
                    out_valid1 <= 1'b1;
                    out_valid2 <= 1'b1;
                    out_valid3 <= 1'b0;
                    out_valid4 <= 1'b0;

                    out_data1  <= final_result[0];
                    out_data2  <= final_result[2];
                    // out_data3  <= final_result[2];
                    // out_data4  <= final_result[3];

                    out_addr1  <= {2'd00, x[5:1], y_out_1[5:1]};
                    out_addr2  <= {2'd00, x[5:1], y_out_3[5:1]};
                    // out_addr3  <= {x[5:0], y_out_3[5:0]};
                    // out_addr4  <= {x[5:0], y_out_4[5:0]};
                end
            end else begin
                out_valid1 <= 1'b0;
                out_valid2 <= 1'b0;
                out_valid3 <= 1'b0;
                out_valid4 <= 1'b0; 
            end
        end else begin
            out_valid1 <= 1'b0;
            out_valid2 <= 1'b0;
            out_valid3 <= 1'b0;
            out_valid4 <= 1'b0;
        end
    end
end

//exe_finish
always @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        exe_finish <= 1'b0;
    end else begin
        if(state == KSD) begin //K, S, D
            if(Kernal_bar != BAR03 | (Dilation_bar != BAR01 && Dilation_bar != BAR02) | (Stride_bar != BAR01 && Stride_bar != BAR02)) exe_finish <= 1;
            // if(Dilation_bar != BAR01 && Dilation_bar != BAR02)exe_finish <= 1;
            // if(Stride_bar != BAR01 && Stride_bar != BAR02) exe_finish <= 1;
        end else if (state == DONE) begin 
            exe_finish <= 1'b1;
        end else begin
            exe_finish <= 1'b0;
        end
    end
end

endmodule
