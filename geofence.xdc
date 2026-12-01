# 設定主時脈腳位 clk 的週期為 30.0 ns (頻率 33.33 MHz)，對齊 2021 IC Contest 官方規格
create_clock -period 30.000 -name clk [get_ports clk]

# 設定所有輸入腳位 (reset, X[9:0], Y[9:0]) 相對於 clk 的最大外部延遲為 5.0 ns
# 目的：讓 Vivado 正確計算 Input-to-Register 路徑，避免出現未約束路徑 (Unconstrained Paths)
set_input_delay  -clock clk -max 5.000 [get_ports {reset X[*] Y[*]}]

# 設定所有輸出腳位 (valid, is_inside) 相對於 clk 的最大外部負載延遲為 5.0 ns
set_output_delay -clock clk -max 5.000 [get_ports {valid is_inside}]