module alu #(
    parameter INST_W = 4,
    parameter INT_W  = 6,
    parameter FRAC_W = 10,
    parameter DATA_W = INT_W + FRAC_W
)(
    input                      i_clk,
    input                      i_rst_n,

    input                      i_in_valid,
    output                     o_busy,
    input         [INST_W-1:0] i_inst,
    input  signed [DATA_W-1:0] i_data_a,
    input  signed [DATA_W-1:0] i_data_b,

    output                     o_out_valid,
    output        [DATA_W-1:0] o_data
);
reg busy;
reg out_valid;
reg signed [DATA_W:0] data; //17bit, 1 more bit to check overflow
assign o_busy = busy;
assign o_data = data;
assign o_out_valid = out_valid;

//states
reg [2:0] state;
reg [4:0] x; //x for calculation latency
reg [3:0] y; //y in INST to get 8 input during matrix transpose
reg [3:0] z; //z in OUTPUT to get 8 output during matrix transpose
reg signed [3:0] inst;
reg sat;
//state control
parameter IDLE = 3'd0, INST = 3'd1, WAIT = 3'd2, SATURATION = 3'd3, OUTPUT = 3'd4;
reg [3:0] next_state;
always @(*) begin
    next_state = state; // default 保持不變

    case(state)
        IDLE: begin
            next_state = INST;
        end
        INST: begin
            if(i_in_valid) begin
                if(i_inst == 4'b1001) begin
                    if(y == 7) next_state = WAIT;
                    // else: 保持 state = INST
                end else begin
                    next_state = WAIT;
                end
            end
            // else: state = INST
        end
        WAIT: begin
            if(x == 0) begin
                if(sat) next_state = SATURATION;
                else next_state = OUTPUT;
            end
            // else: state = WAIT
        end
        SATURATION: begin
            next_state = OUTPUT;
        end
        OUTPUT: begin
            if(inst == 4'b1001) begin
                if(z == 7) next_state = INST;
                // else:  state = OUTPUT
            end else begin
                next_state = INST;
            end
        end
        default: begin
            next_state = state;
        end
    endcase
end

always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        state <= IDLE;
    end else begin
        state <= next_state;
    end
end

//y
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        y <= 0;
    end else begin
        if(state == INST) begin
            if (i_in_valid) begin
                if(i_inst == 4'b1001) begin
                    if(y == 7) y <= 0;
                    else y <= y + 1;
                end
                else y <= 0;
            end
            else y <= y;
        end
        else y <= 0;
    end
end

//z
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        z <= 0;
    end else begin
        if(state == OUTPUT) begin
            if(inst == 4'b1001) begin
                if(z == 7) z <= 0;
                else z <= z + 1;
            end
            else z <= 0;
        end
        else z <= 0;
    end
end

//sat
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        sat <= 0;
    end else begin
        if(state == INST)begin
            if(i_inst == 4'b0000 || i_inst == 4'b0001 || i_inst == 4'b0010 || i_inst == 4'b0011) begin
                sat <= 1;
            end else begin 
                sat <= 0;
            end
        end else begin
            sat <= sat;
        end
    end
end

//x
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        x <= 0;
    end else begin
        if(state == IDLE) begin
            x <= 0;
        end else if(state == INST) begin
            case (i_inst)
                4'b1111:begin
                    x <= 0;
                end
                4'b0000: begin
                    x <= 0;
                end
                4'b0001: begin
                    x <= 0;
                end
                4'b0010: begin
                    x <= 2;
                end
                4'b0011: begin
                    x <= 1;
                end
                4'b0101: begin
                    x <= 0;
                end
                4'b1000: begin
                    x <= 0;
                end
                default: begin
                    x <= 0;
                end
            endcase
        end else begin
            if(x > 0) begin
                x <= x-1;
            end else begin 
                x <= 0;
            end
        end
    end
end

//store inst
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        inst <= -1;
    end else begin
        if(i_in_valid) begin
            inst <= i_inst;
        end 
    end
end

//busy 0:ready for next input, 1:pause input
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        busy <= 0;
    end else begin
        case (state)
            IDLE: begin
                busy <= 0;
            end
            INST: begin
                if(i_in_valid) begin
                    if(i_inst == 4'b1001) begin
                        if(y == 7) begin
                            busy <= 1;
                        end else begin
                            busy <= 0;
                        end
                    end else begin
                        busy <= 1;
                    end
                end else begin
                    busy <= 0;
                end
            end
            WAIT: begin
                busy <= 1;
            end
            OUTPUT: begin
                if(inst == 4'b1001) begin
                    if(z == 7)begin
                        busy <= 0;
                    end else begin
                        busy <= 1;
                    end
                end else begin
                    busy <= 0;
                end  
            end
            default: begin
                busy <= busy;
            end
        endcase
    end
end

//out_valid
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        out_valid <= 0;
    end else begin
        if(state == OUTPUT) begin
            out_valid <= 1;
        end else begin
            out_valid <= 0;
        end
    end
end

//cal
//store op1, op2
reg signed [DATA_W:0] op1; //17bit, 1 more bit to check overflow
reg signed [DATA_W:0] op2;
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        op1 <= 0;
        op2 <= 0;
    end else begin
        op1 <= op1;
        op2 <= op2;
        if(i_in_valid) begin
            op1 <= i_data_a;
            op2 <= i_data_b;
        end 
    end
end

//==================================================================================

//4'b0010: Signed Multiplication & Accumulation
reg [3:0] state_mac; //0: IDLE, 1: op1*op2, 2: put result in acc and rounded, 3: output data fetching
always@(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        state_mac <= 0;
    end else begin
        if(state == INST) begin
            state_mac <= 1;
        end else if(state == WAIT) begin
            if(state_mac < 3) begin
                state_mac <= state_mac+1;
            end else begin
                state_mac <= 0;
            end
        end else begin
            state_mac <= 0;
        end
    end
end
wire signed [31:0] mult;
assign mult = op1*op2;

reg signed [36:0] acc;            
reg signed [36:0] next_acc;
always@(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        acc <= 0; 
        next_acc <= 0;
    end else begin
        if(state == WAIT) begin //mult just done
            if(state_mac == 1) begin
                next_acc <= acc + {{5{mult[31]}}, mult};
            end else if (state_mac == 2) begin
                // Acc saturation
                if (next_acc > 37'sh07fff_ffff)
                    acc <= 37'sh07fff_ffff;
                else if (next_acc < -37'sh08000_0000)
                    acc <= -37'sh08000_0000;
                else
                    acc <= next_acc;
            end
        end else begin
            acc <= acc;
        end
    end
end

reg signed [36:0] rounded;
always@* begin
    if(acc >= 37'sh07fff_fdff) begin
        rounded = 37'sh07fff_ffff;
    end else if (acc == -37'sh08000_0000) begin
        rounded = acc;
    end else begin
        rounded = acc + 37'sd512;
    end
end
// assign rounded = acc + 36'sd512;  // 2^9

//==================================================================================

//4'b0011: Taylor expansion
reg signed[31:0] op1_squared;
reg signed[47:0] op1_cubed;
reg signed[79:0] op1_fifth;
always@* begin
    op1_squared=0;
    op1_cubed=0;
    op1_fifth=0;
    if(state == IDLE) begin
        op1_squared=0;
        op1_cubed=0;
        op1_fifth=0;
    end else begin
        op1_squared = op1*op1;
        op1_cubed = op1_squared*op1;
        op1_fifth = op1_cubed*op1_squared;
    end
end

// reg signed[200:0] n_0;
// reg signed[200:0] n_1;
// reg signed[200:0] n_2;
// always@* begin
//     if(state == IDLE) begin
//         n_0 = 0;
//         n_1 = 0;
//         n_2 = 0;
//     end else begin
//         n_0 = (op1 <<< 40) * 'sd120;
//         n_1 = (op1_cubed <<< 20) * 'sd20;  
//         n_2 = op1_fifth; 
//     end
// end

// reg signed [200:0] Taylor;
// always@(posedge i_clk or negedge i_rst_n) begin
//     if(!i_rst_n) begin
//         Taylor <= 0;
//     end else begin
//         if(state == INST) begin
//             Taylor <= 0;
//         end else if(state == WAIT) begin
//             Taylor <=((((((n_0 - n_1 + n_2)) * 16'sd205 * 16'sd341) >>> 62) + 2'sb01) >>> 1);
//         end else begin
//             Taylor <= Taylor;
//         end
//     end
// end

// wire signed[200:0] tmp;
// wire signed[200:0] tmp1;
// wire signed[200:0] tmp2;
// wire signed[200:0] tmp3;


// assign tmp = n_0 - n_1 + n_2;
// assign tmp1 = ((n_0 - n_1 + n_2)) * 16'sd205 * 16'sd341;
// assign tmp2 = (((n_0 - n_1 + n_2)) * 16'sd205 * 16'sd341) + 64'sd4611686018427387904;
// assign tmp3 = 64'sd4611686018427387904;

reg signed[95:0] n_0;
reg signed[95:0] n_1;
reg signed[95:0] n_2;
always@* begin
    n_0 = 0;
    n_1 = 0;
    n_2 = 0;
    if(state == IDLE) begin
        n_0 = 0;
        n_1 = 0;
        n_2 = 0;
    end else begin
        n_0 = op1 << 50;
        n_1 = op1_cubed*16'sd171 << 20; // 1/6*2^10 = 171
        n_2 = op1_fifth*16'sd9; // 1/120*2^10 = 9
    end
end

reg signed [95:0] Taylor;
always@(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        Taylor <= 0;
    end else begin
        if(state == INST) begin
            Taylor <= 0;
        end else if(state == WAIT) begin
            Taylor <= (((n_0 - n_1 + n_2)>>>49)+1)>>>1;
        end else begin
            Taylor <= Taylor;
        end
    end
end

//==================================================================================

//4'b0111: Count Leading Zeros
reg [4:0] MAX;
integer i;
always @* begin
    MAX = 0;
    if(state == IDLE || state == INST) begin
        MAX = 0;
    end else begin
        for(i=DATA_W - 1; i > 0; i=i-1)begin
            if(op1[i] == 1)begin
                if(MAX <= i)begin
                    MAX = i;
                end
            end
        end
    end
end

reg signed [DATA_W - 1: 0] lead0;
always @* begin
    lead0 = 0;
    if(MAX == 0) begin
        if(op1[0] == 0) begin
            lead0 = DATA_W;
        end else begin
            lead0 = DATA_W-1;
        end
    end else begin
        lead0 = DATA_W - MAX - 1;
    end
end

//==================================================================================

//4'b0110: Right Rotation
reg [4:0] rotation_bits;
always @* begin
    rotation_bits = 0;
    if(state == IDLE || state == INST) begin
        rotation_bits = 0;
    end else begin
        rotation_bits = op2;
    end 
end

reg [DATA_W-1:0] data_a; 
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        data_a <= 0;
    end else begin
        data_a <= 0;
        if(i_in_valid) begin
            data_a <= i_data_a;
        end 
    end
end

reg [DATA_W-1:0] container;
always @* begin
    if(state == IDLE || state == INST) begin
        container = 0;
    end else begin
        if(rotation_bits == 0 || rotation_bits == 16) begin
            container = data_a;
        end else begin
            container = (data_a >> rotation_bits) | (data_a << (DATA_W - rotation_bits));
        end
    end
end

//==================================================================================

//4'b0100: Binary to Gray Code
reg[DATA_W-1:0] g_code;

always @* begin
    g_code = 0;
    if(state == INST) begin
        g_code = 0;
    end else begin
        g_code[DATA_W-1] = op1[DATA_W-1];
        for(i = DATA_W-1; i>0; i=i-1) begin
            g_code[i-1] = (op1[i] ^ op1[i-1]);
        end
    end
end

//==================================================================================

//4'b0101: LRCW
reg [4:0] CPOP;

always@* begin
    CPOP = 0;
    if(state == INST) begin
        CPOP = 0;
    end else begin
        for(i=0; i<16; i=i+1) begin
            if(op1[i] == 1) CPOP = CPOP + 1;
        end
    end
end

reg [DATA_W-1:0] LRCW;
always @* begin
    LRCW = op2;
    if(state == INST) begin
        LRCW = 0;
    end else begin
        if(CPOP == 0) begin
            LRCW = LRCW;
        end else if(CPOP == 16)begin
            LRCW = ~LRCW;
        end else begin
            LRCW = LRCW << CPOP;
            for(i=0; i<CPOP; i=i+1) begin
                if (i <= 15) begin
                    LRCW[CPOP-i-1] = ~op2[15-i];
                end 
            end
        end
        
    end
end

//==================================================================================

//4'b1000: Reverse Match4
reg signed [DATA_W-1:0] RM4;
always @* begin
    RM4=-1;
    if(state == INST) begin
        RM4=-1;
    end else begin
        RM4[15-:3] = 3'b000;
        for(i=0; i<13; i=i+1)begin
            if(op1[i+:4] == op2[(15-i)-:4]) RM4[i]=1;
            else RM4[i]=0; 
        end
    end
end

//==================================================================================

//4'b1001: Matrix_Transpose
reg [1:0] mat [7:0][7:0];
reg row;
integer j;

always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        for( i=0; i<8; i=i+1) begin
            for(j=0; j<8; j=j+1) begin
                mat[i][j] <= 0;
            end
        end
    end else begin
        if(state == INST) begin
            if(i_in_valid)begin
                for(i=0; i<8; i=i+1) begin
                    mat[7-i][y] <= i_data_a[2*i+:2];
                end
            end else begin
                // mat <= mat;
                for( i=0; i<8; i=i+1) begin
                    for(j=0; j<8; j=j+1) begin
                        mat[i][j] <= mat[i][j];
                    end
                end
            end
        end else begin
            // mat <= mat;
            for( i=0; i<8; i=i+1) begin
                for(j=0; j<8; j=j+1) begin
                    mat[i][j] <= mat[i][j];
                end
            end
        end
    end
end

//==================================================================================

//different inst for final data result
always @(posedge i_clk or negedge i_rst_n) begin
    if(!i_rst_n) begin
        data <= 0;
    end else begin
        if(state == IDLE) begin
            data <= 0;
        end else if (state == INST || state == WAIT)begin
            case(inst)
                4'b0000: begin
                    data <= op1 + op2;
                end
                4'b0001: begin
                    data <= op1 - op2;
                end
                4'b0010: begin
                    data <= {rounded[36],rounded[24:10]};
                end
                4'b0011: begin
                    data <= {Taylor[31], Taylor[14:0]};
                end
                4'b0100: begin
                    data <= g_code;
                end
                4'b0101: begin
                    data <= LRCW;
                end
                4'b0110: begin
                    data <= container;
                end
                4'b0111: begin
                    data <= lead0;
                end
                4'b1000: begin
                    data <= RM4;
                end
                4'b1001: begin
                    data <= {mat[z][0], mat[z][1], mat[z][2], mat[z][3],
                        mat[z][4], mat[z][5], mat[z][6], mat[z][7] };
                end
            endcase
        end else if(state == SATURATION) begin
            if(inst == 4'b0000 || inst == 4'b0001) begin
                if(data[DATA_W:DATA_W-1] == 'b01) begin
                    data <= 32767;
                end else if (data[DATA_W:DATA_W-1] == 'b10) begin
                    data <= -32768;
                end else begin
                    data <= data;
                end
            end else begin
                data <= data;
            end
        end else if(state == OUTPUT) begin
            if(inst == 4'b1001) begin
                data <= {mat[z][0], mat[z][1], mat[z][2], mat[z][3],
                        mat[z][4], mat[z][5], mat[z][6], mat[z][7] };
            end else begin
                data <= data;
            end
        end else begin
            data <= data;
        end
    end
end

endmodule