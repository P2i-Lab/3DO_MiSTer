# hdmi_pll.tcl (2026-12-10): keep the HDMI PLL's output on the counter that Main_MiSTer rewrites.
# For each video mode Main_MiSTer sets the HDMI pixel clock by rewriting the PLL's C counter 0 (video.cpp setPLL: address 5,
# counter select bits 0). Quartus may route outclk_0 through another physical counter; the rewrite then misses the output, the
# pixel clock keeps its compile-time value and the TV gets a wrong format. The two builds whose HDMI failed on the board had the
# output at PLLOUTPUTCOUNTER_X0_Y7_N1; every build that worked on HDMI had it at PLLOUTPUTCOUNTER_X0_Y5_N1.
set_location_assignment FRACTIONALPLL_X0_Y1_N0 -to "pll_hdmi:pll_hdmi|pll_hdmi_0002:pll_hdmi_inst|altera_pll:altera_pll_i|altera_cyclonev_pll:cyclonev_pll|altera_cyclonev_pll_base:fpll_0|fpll"
set_location_assignment PLLOUTPUTCOUNTER_X0_Y5_N1 -to "pll_hdmi:pll_hdmi|pll_hdmi_0002:pll_hdmi_inst|altera_pll:altera_pll_i|altera_cyclonev_pll:cyclonev_pll|counter[0].output_counter"
