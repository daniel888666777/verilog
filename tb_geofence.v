`timescale 1ns/1ps
`define END_CYCLE 1000000 // 防死鎖上限 (對齊官方規格書第 6 頁)

// ============================================================================
// 測試平台：tb_geofence
// 功能說明：
//   1. 內建官方規格書附錄三 (第 8~9 頁) 全部 50 筆測試物件 (O1 ~ O50)。
//   2. 採用 negedge 送資料、posedge 檢查結果的標準無競爭 (Race-Free) 寫法。
//   3. 每筆測資自動輪替接收器的輸入起始順序，徹底壓力測試排序邏輯。
// ============================================================================
module tb_geofence;

    localparam CLK_PERIOD = 30; // 官方評分標準指定時脈週期 = 30 ns

    reg        clk;
    reg        reset;
    reg  [9:0] X;
    reg  [9:0] Y;
    wire       valid;
    wire       is_inside;

    integer pass_cnt;     // 通過筆數統計
    integer fail_cnt;     // 失敗筆數統計
    integer total_cycles; // 總模擬週期數統計 (做 PPA Latency 比較時很有用)

    // 實例化待測電路 (DUT: Device Under Test)
    geofence u_geofence (
        .clk       (clk),
        .reset     (reset),
        .X         (X),
        .Y         (Y),
        .valid     (valid),
        .is_inside (is_inside)
    );

    // 產生 30 ns 週期時脈 (每 15 ns 反相一次)
    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    // 週期計數器與超時看門狗 (防止 FSM 卡死導致模擬跑不完)
    always @(posedge clk) begin
        if (reset)
            total_cycles <= 0;
        else begin
            total_cycles <= total_cycles + 1;
            if (total_cycles >= `END_CYCLE) begin
                $display("[ERROR] Simulation timeout after %0d cycles!", total_cycles);
                $finish;
            end
        end
    end

    // ------------------------------------------------------------------------
    // 單筆測資執行任務 (Task)：完全比照官方規格書圖三時序驅動訊號
    //   id      : 物件編號 (1 ~ 50)
    //   poly_id : 對應官方附錄三的 4 組圍籬 (1=圖一, 2=圖二, 3=圖三, 4=圖四)
    //   ox, oy  : 待測物體座標
    //   exp     : 預期正確答案 (1=圖上綠點/圍籬內, 0=圖上藍點/圍籬外)
    // ------------------------------------------------------------------------
    task run_case;
        input integer id;
        input integer poly_id;
        input [9:0]   ox;
        input [9:0]   oy;
        input         exp;

        reg [9:0] px [0:5];
        reg [9:0] py [0:5];
        integer k;
        integer rot;
        integer p_idx;
        begin
            // 依據 poly_id 載入刻意「打亂順序」的 6 顆接收器座標
            case (poly_id)
                1: begin // 測試樣本圖一紅點
                    px[0] = 10'd980; py[0] = 10'd120;
                    px[1] = 10'd300; py[1] = 10'd800;
                    px[2] = 10'd130; py[2] = 10'd210;
                    px[3] = 10'd710; py[3] = 10'd620;
                    px[4] = 10'd103; py[4] = 10'd500;
                    px[5] = 10'd400; py[5] = 10'd80;
                end
                2: begin // 測試樣本圖二紅點
                    px[0] = 10'd321;  py[0] = 10'd127;
                    px[1] = 10'd1010; py[1] = 10'd643;
                    px[2] = 10'd321;  py[2] = 10'd870;
                    px[3] = 10'd970;  py[3] = 10'd280;
                    px[4] = 10'd567;  py[4] = 10'd1003;
                    px[5] = 10'd432;  py[5] = 10'd123;
                end
                3: begin // 測試樣本圖三紅點
                    px[0] = 10'd503; py[0] = 10'd521;
                    px[1] = 10'd43;  py[1] = 10'd1003;
                    px[2] = 10'd694; py[2] = 10'd768;
                    px[3] = 10'd10;  py[3] = 10'd664;
                    px[4] = 10'd694; py[4] = 10'd1023;
                    px[5] = 10'd302; py[5] = 10'd423;
                end
                default: begin // 測試樣本圖四紅點
                    px[0] = 10'd755; py[0] = 10'd510;
                    px[1] = 10'd103; py[1] = 10'd50;
                    px[2] = 10'd982; py[2] = 10'd280;
                    px[3] = 10'd298; py[3] = 10'd560;
                    px[4] = 10'd710; py[4] = 10'd50;
                    px[5] = 10'd103; py[5] = 10'd340;
                end
            endcase

            // 每次測試輪換不同的起始原點 P[0]，確保任何輸入排列都能正確排序
            rot = id % 6;

            // 步驟 1：在目前 negedge clk 送出待測物體座標，讓下一個 posedge clk 鎖存
            X = ox;
            Y = oy;
            @(negedge clk);

            // 步驟 2：連續 6 個週期送出 6 顆接收器座標
            for (k = 0; k < 6; k = k + 1) begin
                p_idx = (k + rot) % 6;
                X = px[p_idx];
                Y = py[p_idx];
                @(negedge clk);
            end

            // 步驟 3：等待 DUT 拉高 valid，並在 posedge clk 取樣比對 is_inside
            @(posedge clk);
            while (valid !== 1'b1) begin
                @(posedge clk);
            end

            if (is_inside === exp) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] Object %2d (Poly %0d): Expected = %b, Got = %b", id, poly_id, exp, is_inside);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] Object %2d (Poly %0d): Expected = %b, Got = %b", id, poly_id, exp, is_inside);
            end

            // 步驟 4：移至下一個 negedge clk，順便檢查 valid 是否已照規格歸零
            // (離開 task 後下一筆 run_case 會直接在這拍送新物體，無縫銜接圖三時序！)
            @(negedge clk);
            if (valid !== 1'b0) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] Object %2d: valid 沒有在下一週期歸零！", id);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // 主測試流程：Reset 後連續執行官方 50 筆測資 (O1 ~ O50)
    // ------------------------------------------------------------------------
    initial begin
        reset        = 1'b1;
        X            = 10'd0;
        Y            = 10'd0;
        pass_cnt     = 0;
        fail_cnt     = 0;
        total_cycles = 0;

        // 維持 2 拍 Reset 後，在時脈負緣釋放 Reset
        @(negedge clk);
        @(negedge clk);
        reset = 1'b0;

        // 依編號 1 ~ 50 逐筆驗證官方測試樣本
        run_case( 1, 4, 10'd220,  10'd320, 1'b1);
        run_case( 2, 4, 10'd220,  10'd720, 1'b0);
        run_case( 3, 1, 10'd140,  10'd160, 1'b0);
        run_case( 4, 4, 10'd140,  10'd160, 1'b1);
        run_case( 5, 4, 10'd410,  10'd510, 1'b1);
        run_case( 6, 4, 10'd20,   10'd625, 1'b0);
        run_case( 7, 4, 10'd850,  10'd100, 1'b0);
        run_case( 8, 1, 10'd20,   10'd625, 1'b0);
        run_case( 9, 3, 10'd341,  10'd996, 1'b1);
        run_case(10, 1, 10'd1021, 10'd680, 1'b0);
        run_case(11, 3, 10'd152,  10'd700, 1'b1);
        run_case(12, 1, 10'd500,  10'd675, 1'b1);
        run_case(13, 3, 10'd632,  10'd635, 1'b0);
        run_case(14, 2, 10'd336,  10'd492, 1'b1);
        run_case(15, 4, 10'd420,  10'd710, 1'b0);
        run_case(16, 1, 10'd898,  10'd992, 1'b0);
        run_case(17, 1, 10'd872,  10'd343, 1'b0);
        run_case(18, 3, 10'd500,  10'd675, 1'b1);
        run_case(19, 3, 10'd623,  10'd870, 1'b1);
        run_case(20, 1, 10'd220,  10'd320, 1'b1);
        run_case(21, 2, 10'd400,  10'd957, 1'b0);
        run_case(22, 4, 10'd872,  10'd225, 1'b1);
        run_case(23, 4, 10'd400,  10'd210, 1'b1);
        run_case(24, 3, 10'd300,  10'd492, 1'b1);
        run_case(25, 2, 10'd782,  10'd926, 1'b0);
        run_case(26, 2, 10'd623,  10'd870, 1'b1);
        run_case(27, 4, 10'd500,  10'd800, 1'b0);
        run_case(28, 3, 10'd20,   10'd625, 1'b0);
        run_case(29, 2, 10'd220,  10'd620, 1'b0);
        run_case(30, 4, 10'd872,  10'd343, 1'b1);
        run_case(31, 3, 10'd100,  10'd100, 1'b0);
        run_case(32, 3, 10'd973,  10'd768, 1'b0);
        run_case(33, 2, 10'd632,  10'd635, 1'b1);
        run_case(34, 1, 10'd410,  10'd510, 1'b1);
        run_case(35, 3, 10'd220,  10'd620, 1'b1);
        run_case(36, 4, 10'd1021, 10'd50,  1'b0);
        run_case(37, 3, 10'd782,  10'd926, 1'b0);
        run_case(38, 1, 10'd300,  10'd910, 1'b0);
        run_case(39, 2, 10'd641,  10'd220, 1'b1);
        run_case(40, 1, 10'd872,  10'd225, 1'b1);
        run_case(41, 2, 10'd645,  10'd166, 1'b0);
        run_case(42, 2, 10'd973,  10'd799, 1'b0);
        run_case(43, 2, 10'd792,  10'd499, 1'b1);
        run_case(44, 1, 10'd400,  10'd210, 1'b1);
        run_case(45, 3, 10'd645,  10'd100, 1'b0);
        run_case(46, 1, 10'd220,  10'd720, 1'b0);
        run_case(47, 1, 10'd130,  10'd80,  1'b0);
        run_case(48, 2, 10'd500,  10'd675, 1'b1);
        run_case(49, 2, 10'd100,  10'd100, 1'b0);
        run_case(50, 2, 10'd321,  10'd1000, 1'b0);

        // 印出最終總結與平均每筆測資花費的週期數
        $display("--------------------------------------------------");
        $display("-- Simulation finish, Pass = %0d, Fail = %0d", pass_cnt, fail_cnt);
        $display("-- Total Cycles = %0d (Avg = %0d cycles/object)", total_cycles, total_cycles / 50);
        $display("--------------------------------------------------");
        $finish;
    end

endmodule