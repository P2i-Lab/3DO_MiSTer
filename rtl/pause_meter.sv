//============================================================================
//  Memory pause meter (debug option).
//
//  The console is paused while it waits for the DDR3 (the part of the VRAM that
//  does not fit in the FPGA memory, the BIOS ROM, the NVRAM): the CPU and MADAM
//  lose that time while the video keeps running, which slows games down. This
//  measures, for each frame, the share of the time spent paused, in total and
//  by cause, and draws one bar per measure over the top-left of the picture:
//    1. red     all pauses
//    2. yellow  VRAM in DDR3: random access not in the cache (ddr_busy)
//    3. cyan    VRAM page transfer (SPORT) still running (VRAM_LRDY/RRDY low)
//    4. green   BIOS ROM or NVRAM access in DDR3 (ddr_io_busy)
//    5. magenta longest single pause of the frame, 1 pixel per microsecond
//               (0-255 us), light marks at 90 and 181 us: the DSP input FIFOs
//               hold 8 samples (181 us at 44.1 kHz) and the DMA that refills
//               them stops during a pause while the DSP keeps playing, so
//               longer pauses can make the sound crackle.
//  Bars 1-4 are 256 pixels long for 100 %, with grey marks every 25 %; a white
//  mark holds the highest value of the last 64 frames.
//============================================================================
module P3DO_PAUSE_METER
(
	input             CLK,         // clk_sys
	input             PAUSE,       // the console is paused
	input             DDR_BUSY,    // causes, counted while PAUSE is set
	input             VRAM_WAIT,
	input             IO_BUSY,
	input             ENABLE,      // OSD option (CLK domain)

	input             VCLK,        // video clock
	input             CE_PIX,
	input             HBL_N,
	input             VBL_N,
	input      [23:0] RGB_IN,
	output     [23:0] RGB_OUT      // RGB_IN unchanged when the option is off
);

	//------------------------------------------------------------------------
	// Measure (CLK domain)
	//------------------------------------------------------------------------
	reg  [ 2:0] vbl_sync;
	always @(posedge CLK) vbl_sync <= {vbl_sync[1:0], VBL_N};
	wire        frame_end = vbl_sync[2] & ~vbl_sync[1];	// start of the vertical blank

	reg  [23:0] frame_cnt;
	reg  [23:0] cnt[4];
	reg  [23:0] snap_frame;
	reg  [23:0] snap[4];
	reg  [ 7:0] bar[5], peak[5];

	// Longest pause: microseconds of the pause in progress (50 clk_sys cycles), longest of the frame
	reg  [ 5:0] us_pre;
	reg  [ 7:0] run_us, max_us;
	reg  [ 5:0] peak_age;
	reg         shadow_tgl;

	// Division of each count by the frame length: bar = 256 * count / frame (0..255, 100 % = 255)
	reg  [ 2:0] div_idx = 3'd5;	// 0..3 bar being computed, 4 peaks, 5 idle
	reg  [ 3:0] div_bit;
	reg  [23:0] div_rem;	// stays below the frame length
	reg  [ 7:0] div_q;
	wire [24:0] div_rem2 = {div_rem, 1'b0};
	wire [24:0] div_sub = div_rem2 - {1'b0, snap_frame};

	always @(posedge CLK) begin
		if (PAUSE) begin
			if (us_pre == 6'd49) begin
				us_pre <= 6'd0;
				if (~&run_us) run_us <= run_us + 8'd1;
			end
			else us_pre <= us_pre + 6'd1;
		end
		else begin
			us_pre <= 6'd0;
			run_us <= 8'd0;
		end

		if (frame_end) begin
			snap_frame <= frame_cnt;
			snap[0] <= cnt[0];
			snap[1] <= cnt[1];
			snap[2] <= cnt[2];
			snap[3] <= cnt[3];
			frame_cnt <= 24'd1;
			cnt[0] <= {23'd0, PAUSE};
			cnt[1] <= {23'd0, PAUSE & DDR_BUSY};
			cnt[2] <= {23'd0, PAUSE & VRAM_WAIT};
			cnt[3] <= {23'd0, PAUSE & IO_BUSY};
			div_idx <= 3'd0;
			div_bit <= 4'd0;
			bar[4] <= max_us > run_us ? max_us : run_us;
			max_us <= run_us;	// a pause in progress counts in the new frame too
		end
		else begin
			if (run_us > max_us) max_us <= run_us;
			if (~&frame_cnt) frame_cnt <= frame_cnt + 24'd1;
			if (PAUSE && ~&cnt[0]) cnt[0] <= cnt[0] + 24'd1;
			if (PAUSE && DDR_BUSY && ~&cnt[1]) cnt[1] <= cnt[1] + 24'd1;
			if (PAUSE && VRAM_WAIT && ~&cnt[2]) cnt[2] <= cnt[2] + 24'd1;
			if (PAUSE && IO_BUSY && ~&cnt[3]) cnt[3] <= cnt[3] + 24'd1;

			if (!div_idx[2]) begin
				if (div_bit == 4'd0) begin
					div_rem <= snap[div_idx[1:0]];
					div_q <= '0;
					div_bit <= 4'd1;
				end
				else if (div_bit <= 4'd8) begin
					// one quotient bit per clock: r = 2r, q = 2q + (r >= frame)
					if (!div_sub[24]) begin
						div_rem <= div_sub[23:0];
						div_q <= {div_q[6:0], 1'b1};
					end
					else begin
						div_rem <= div_rem2[23:0];
						div_q <= {div_q[6:0], 1'b0};
					end
					div_bit <= div_bit + 4'd1;
				end
				else begin
					// count == frame gives 256 * frame / frame: shown as 255
					bar[{1'b0, div_idx[1:0]}] <= (snap[div_idx[1:0]] >= snap_frame && snap_frame != 0) ? 8'd255 : div_q;
					div_bit <= 4'd0;
					div_idx <= div_idx + 3'd1;
				end
			end
		end

		// Peaks, refreshed once all bars of the frame are computed
		if (div_idx == 3'd4) begin
			div_idx <= 3'd5;
			peak_age <= peak_age + 6'd1;
			for (int i = 0; i < 5; i++) begin
				if (bar[i] > peak[i] || peak_age == 6'd63) peak[i] <= bar[i];
			end
			shadow_tgl <= ~shadow_tgl;
		end
	end

	//------------------------------------------------------------------------
	// Draw (VCLK domain)
	//------------------------------------------------------------------------
	reg  [ 2:0] tgl_sync, en_sync;
	reg  [ 7:0] vbar[5], vpeak[5];
	always @(posedge VCLK) begin
		tgl_sync <= {tgl_sync[1:0], shadow_tgl};
		en_sync <= {en_sync[1:0], ENABLE};
		if (tgl_sync[2] != tgl_sync[1]) begin	// the bars are stable for a whole frame after the toggle
			for (int i = 0; i < 5; i++) begin
				vbar[i] <= bar[i];
				vpeak[i] <= peak[i];
			end
		end
	end

	// Bars of 6 lines every 8 lines from line Y0, 256 pixels from pixel X0, on a dark box
	localparam [9:0] X0 = 10'd16;
	localparam [9:0] Y0 = 10'd24;

	// Position of the pixel on RGB_IN: x counts the pixels of the active line, y the active lines
	reg  [ 9:0] x;
	reg  [ 9:0] y;
	reg         hbl_old;
	always @(posedge VCLK) begin
		if (CE_PIX) begin
			hbl_old <= HBL_N;
			if (!HBL_N) x <= '0;
			else if (~&x) x <= x + 10'd1;
			if (!VBL_N) y <= '0;
			else if (hbl_old && !HBL_N && ~&y) y <= y + 10'd1;	// end of an active line
		end
	end

	wire [ 7:0] bx = x[7:0] - X0[7:0];	// position in the bar (only used inside it)
	wire [ 5:0] by = y[5:0] - Y0[5:0];
	wire [ 2:0] row = by[5:3];
	wire        in_box = x + 10'd1 >= X0 && x <= X0 + 10'd256 && y + 10'd1 >= Y0 && y < Y0 + 10'd39;
	wire        in_bar = x >= X0 && x < X0 + 10'd256 && y >= Y0 && y < Y0 + 10'd40 && by[2:0] < 3'd6;

	function automatic [23:0] Color(input [2:0] i);
		case (i)
			3'd0: Color = 24'hFF4040;
			3'd1: Color = 24'hFFD000;
			3'd2: Color = 24'h00D0FF;
			3'd3: Color = 24'h40FF40;
			default: Color = 24'hFF40FF;
		endcase
	endfunction

	reg  [23:0] ovl;
	always_comb begin
		ovl = 24'h202020;
		if (in_bar) begin
			if (bx[7:0] == vpeak[row] && vpeak[row] != 8'd0) ovl = 24'hFFFFFF;
			else if (bx[7:0] < vbar[row]) ovl = Color(row);
			else if (row == 3'd4 && (bx[7:0] == 8'd90 || bx[7:0] == 8'd181)) ovl = 24'hB0B0B0;
			else if (bx[5:0] == 6'd63) ovl = 24'h707070;
		end
	end
	assign RGB_OUT = en_sync[2] && in_box ? ovl : RGB_IN;

endmodule
//============================================================================
//  Line check overlay v6 (debug option "Line check"). What the video of the lines got and what stopped the console,
//  counted from the moment the option is turned on. Ten rows under the "Screens/cel/fps" box (left of the picture), hex:
//    L xxxx   lines whose start transfer came after their shifting had started (late line starts)
//    T xxx    longest time from a line's start request (HCOUNT 1469) to its second start transfer, in video counts (the
//             shifting starts 99 counts after the request; 7FF: a line got no transfer at all)
//    W xxxx   lines where a video word was shifted out before the serial register held it (a word of the line's row
//             already there, even from before a write to that row, is not counted: the real VRAM shows that row's words too)
//    P xx     longest single pause of the console, in whole microseconds
//    A xx     what the console waited for during its longest pauses (every pause of length P adds its flags)
//    B xx     what the console waited for while its slowest line starts waited for their transfer (every line start of
//             length T adds its flags)
//    C xx     longest continuous pause on the SDRAM side (video memory cache, main memory, serial-port freeze), in us
//    D xx     longest continuous pause on the DDR3 (BIOS ROM, save memory, kanji ROM, other), in us
//    E ww ss bb  SDRAM blocks of the video memory cache (32 pairs each, both halves) during the longest pause: ww writes of
//             rows the CPU filled or copied (dirty rows), ss fills of the video's serial register, bb fills of the CPU's copy
//             register (the row a copy reads); of the pauses of length P, the one with the most blocks
//    F vvv k  that pause: vvv the line (MADAM's VCOUNT) where it started, k the CPU's serial-port work during it: 1 a copy
//             of a row (masked write transfer), 2 a flash write, 3 both, 0 neither
//  Flags: 01 DDR3 read of the BIOS or kanji ROM, 02 DDR3 access to the save memory, 04 video memory cache not ready, 08 main
//  memory (SDRAM), 10 freeze while the SDRAM serves the serial port, 20 debug pause, 40 the save file moving between the SD card
//  and the DDR3 meanwhile, 80 DDR3 port of the old video memory (never expected). A row is red for 10 seconds after its value
//  changes (T and B only when the line start concerned took 100 counts or more).
//============================================================================
module P3DO_LINE_CHECK
(
	input             CLK,          // clk_sys
	input             PAUSE,
	input      [ 7:0] SRC,          // what the console waits for (flags above), registered in the CLK domain
	input      [10:0] LS_T,
	input             LS_STB,
	input             LS_LATE,
	input             LS_RUN,       // a line's start request waits for its second start transfer
	input      [15:0] STALE_LINES,  // free-running count from clk_mem (same PLL as CLK)
	input      [ 7:0] BLK_W,        // free-running counts from clk_mem of the cache's SDRAM blocks: dirty-row writes,
	input      [ 7:0] BLK_S,        //   serial-register fills,
	input      [ 7:0] BLK_B,        //   copy-register fills
	input      [ 1:0] CPY,          // the CPU's flash write (1) / masked write transfer (0) under way (clk_mem)
	input      [ 9:0] VCNT,         // MADAM's line counter (CLK domain)
	input             ENABLE,       // OSD option (CLK domain)

	input             VCLK,         // video clock
	input             CE_PIX,
	input             HBL_N,
	input             VBL_N,
	input      [23:0] RGB_IN,
	output     [23:0] RGB_OUT       // RGB_IN unchanged when the option is off
);

	//------------------------------------------------------------------------
	// Measure (CLK domain)
	//------------------------------------------------------------------------
	reg  [ 2:0] vbl_sync;
	always @(posedge CLK) vbl_sync <= {vbl_sync[1:0], VBL_N};
	wire        frame_end = vbl_sync[2] & ~vbl_sync[1];	// start of the vertical blank

	reg         en_old;
	reg  [15:0] lates, stale, stale_base, stale_q;
	reg  [10:0] tmax;
	reg  [ 7:0] pmax, pcur, cmax, ccur, dmax, dcur;
	reg  [ 5:0] pdiv, cdiv, ddiv;
	reg  [ 7:0] aflags, bflags, pflags, lflags;	// A, B, and the flags of the pause and of the line start under way
	reg  [ 7:0] bw_q, bs_q, bb_q, bw_0, bs_0, bb_0;	// block counts, and their values before the pause under way
	reg  [ 1:0] cp_q, pcp;					// the CPU's serial-port work, and what of it the pause under way saw
	reg  [ 9:0] pline;					// the line where the pause under way started
	reg         p_old;
	reg  [ 7:0] ew, es, eb;					// E
	reg  [ 9:0] fline;					// F
	reg  [ 1:0] fcp;
	reg  [ 9:0] age_l, age_t, age_w, age_p, age_a, age_b, age_c, age_d, age_e, age_f;	// fields since the row last changed (saturate at 3FF)
	reg  [15:0] s_lates, s_stale;			// copies taken at the end of each field for the video clock
	reg  [10:0] s_tmax;
	reg  [ 7:0] s_pmax, s_cmax, s_dmax;
	reg  [ 7:0] s_aflags, s_bflags;
	reg  [ 7:0] s_ew, s_es, s_eb;
	reg  [ 9:0] s_fline;
	reg  [ 1:0] s_fcp;
	reg  [15:0] s_red;
	reg         shadow_tgl;
	wire [15:0] stale_now = stale_q - stale_base;
	wire [ 7:0] src_p = PAUSE ? SRC : 8'd0;	// what the console waits for while it is paused
	wire        c_src = |src_p[4:2];
	wire        d_src = |{src_p[7], src_p[1:0]};
	wire [ 7:0] cw = bw_q - bw_0;				// blocks of the pause under way
	wire [ 7:0] cs = bs_q - bs_0;
	wire [ 7:0] cb = bb_q - bb_0;
	wire [ 9:0] ctot = {2'd0, cw} + {2'd0, cs} + {2'd0, cb};
	wire [ 9:0] etot = {2'd0, ew} + {2'd0, es} + {2'd0, eb};

	always @(posedge CLK) begin
		en_old <= ENABLE;
		stale_q <= STALE_LINES;
		bw_q <= BLK_W;
		bs_q <= BLK_S;
		bb_q <= BLK_B;
		cp_q <= CPY;
		p_old <= PAUSE;
		if (!PAUSE) begin
			bw_0 <= bw_q;
			bs_0 <= bs_q;
			bb_0 <= bb_q;
		end
		if (PAUSE && !p_old) begin
			pline <= VCNT;
			pcp <= cp_q;
		end
		else if (PAUSE) pcp <= pcp | cp_q;
		if (ENABLE && !en_old) begin
			lates <= 16'd0;
			tmax <= 11'd0;
			{pmax, pcur, cmax, ccur, dmax, dcur} <= '0;
			{pdiv, cdiv, ddiv} <= '0;
			{aflags, bflags, pflags, lflags} <= '0;
			{ew, es, eb} <= '0;
			fline <= 10'd0;
			fcp <= 2'd0;
			stale <= 16'd0;
			stale_base <= stale_q;
			{age_l, age_t, age_w, age_p, age_a, age_b, age_c, age_d, age_e, age_f} <= {10{10'h3FF}};
		end
		else begin
			if (frame_end) begin
				if (~&age_l) age_l <= age_l + 10'd1;
				if (~&age_t) age_t <= age_t + 10'd1;
				if (~&age_w) age_w <= age_w + 10'd1;
				if (~&age_p) age_p <= age_p + 10'd1;
				if (~&age_a) age_a <= age_a + 10'd1;
				if (~&age_b) age_b <= age_b + 10'd1;
				if (~&age_c) age_c <= age_c + 10'd1;
				if (~&age_d) age_d <= age_d + 10'd1;
				if (~&age_e) age_e <= age_e + 10'd1;
				if (~&age_f) age_f <= age_f + 10'd1;
				s_lates <= lates;
				s_tmax <= tmax;
				s_stale <= stale;
				s_pmax <= pmax;
				s_aflags <= aflags;
				s_bflags <= bflags;
				s_cmax <= cmax;
				s_dmax <= dmax;
				s_ew <= ew;
				s_es <= es;
				s_eb <= eb;
				s_fline <= fline;
				s_fcp <= fcp;
				s_red <= {6'd0, age_f < 10'd600, age_e < 10'd600,
				          age_d < 10'd600, age_c < 10'd600, age_b < 10'd600, age_a < 10'd600,
				          age_p < 10'd600, age_w < 10'd600, age_t < 10'd600, age_l < 10'd600};
				shadow_tgl <= ~shadow_tgl;
			end
			// line starts: L, T, B
			if (LS_STB) begin
				if (LS_LATE && ~&lates) begin
					lates <= lates + 16'd1;
					age_l <= 10'd0;
				end
				if (LS_T > tmax) begin
					tmax <= LS_T;
					bflags <= lflags;
					if (LS_T >= 11'd100) begin
						age_t <= 10'd0;
						age_b <= 10'd0;
					end
				end
				else if (LS_T == tmax && (bflags | lflags) != bflags) begin
					bflags <= bflags | lflags;
					if (LS_T >= 11'd100) age_b <= 10'd0;
				end
				lflags <= LS_RUN ? src_p : 8'd0;	// a request that came while the previous one still waited (7FF) starts again
			end
			else if (LS_RUN) lflags <= lflags | src_p;
			// W
			if (stale_now != stale) begin
				stale <= stale_now;
				age_w <= 10'd0;
			end
			// P, A, E, F: whole microseconds (CLK 50 MHz)
			if (PAUSE) begin
				pflags <= pflags | src_p;
				if (pdiv == 6'd49) begin
					pdiv <= 6'd0;
					if (~&pcur) pcur <= pcur + 8'd1;
				end
				else pdiv <= pdiv + 6'd1;
			end
			else begin
				pdiv <= 6'd0;
				pcur <= 8'd0;
				pflags <= 8'd0;
				if (pcur > pmax) begin
					pmax <= pcur;
					aflags <= pflags;
					age_p <= 10'd0;
					age_a <= 10'd0;
				end
				else if (pcur != 8'd0 && pcur == pmax && (aflags | pflags) != aflags) begin
					aflags <= aflags | pflags;
					age_a <= 10'd0;
				end
				if (pcur > pmax || (pcur != 8'd0 && pcur == pmax && ctot > etot)) begin
					ew <= cw;
					es <= cs;
					eb <= cb;
					fline <= pline;
					fcp <= pcp;
					if (cw != ew || cs != es || cb != eb) age_e <= 10'd0;
					if (pline != fline || pcp != fcp) age_f <= 10'd0;
				end
			end
			// C: longest continuous pause on the SDRAM side
			if (c_src) begin
				if (cdiv == 6'd49) begin
					cdiv <= 6'd0;
					if (~&ccur) ccur <= ccur + 8'd1;
				end
				else cdiv <= cdiv + 6'd1;
			end
			else begin
				cdiv <= 6'd0;
				ccur <= 8'd0;
				if (ccur > cmax) begin
					cmax <= ccur;
					age_c <= 10'd0;
				end
			end
			// D: longest continuous pause on the DDR3
			if (d_src) begin
				if (ddiv == 6'd49) begin
					ddiv <= 6'd0;
					if (~&dcur) dcur <= dcur + 8'd1;
				end
				else ddiv <= ddiv + 6'd1;
			end
			else begin
				ddiv <= 6'd0;
				dcur <= 8'd0;
				if (dcur > dmax) begin
					dmax <= dcur;
					age_d <= 10'd0;
				end
			end
		end
	end

`ifdef VERILATOR
	// simulation only: every late or slow line start with what the console waited for meanwhile, and the counts at the end
	// of a field when one of them changed
	reg  [15:0] p_lates, p_stale;
	reg  [ 7:0] p_pmax, p_cmax, p_dmax;
	reg  [ 7:0] p_aflags, p_bflags;
	reg  [ 7:0] p_ew, p_es, p_eb;
	reg  [ 9:0] p_fline;
	reg  [ 1:0] p_fcp;
	reg  [31:0] p_field;
	always @(posedge CLK) begin
		if (LS_STB && (LS_LATE || LS_T >= 11'd100))
			$display("[lc] field %0d line start %0d counts%s waits %02x", p_field, LS_T, LS_LATE ? " LATE" : "", lflags);
		if (frame_end) begin
			p_field <= p_field + 32'd1;
			if (lates != p_lates || stale != p_stale || pmax != p_pmax || aflags != p_aflags || bflags != p_bflags ||
			    cmax != p_cmax || dmax != p_dmax || ew != p_ew || es != p_es || eb != p_eb || fline != p_fline || fcp != p_fcp ||
			    p_field % 300 == 0)
				$display("[lc] field %0d end: late %0d longest %0d stale %0d pause %0d us A %02x B %02x C %0d us D %0d us E %02x %02x %02x F %03x %0d (on %0d)",
				         p_field, lates, tmax, stale, pmax, aflags, bflags, cmax, dmax, ew, es, eb, fline, fcp, ENABLE);
			p_lates <= lates;
			p_stale <= stale;
			p_pmax <= pmax;
			p_aflags <= aflags;
			p_bflags <= bflags;
			p_cmax <= cmax;
			p_dmax <= dmax;
			p_ew <= ew;
			p_es <= es;
			p_eb <= eb;
			p_fline <= fline;
			p_fcp <= fcp;
		end
	end
`endif

	//------------------------------------------------------------------------
	// Draw (VCLK domain)
	//------------------------------------------------------------------------
	reg  [ 2:0] tgl_sync, en_sync;
	reg  [15:0] v_lates, v_stale;
	reg  [10:0] v_tmax;
	reg  [ 7:0] v_pmax, v_cmax, v_dmax;
	reg  [ 7:0] v_aflags, v_bflags;
	reg  [ 7:0] v_ew, v_es, v_eb;
	reg  [ 9:0] v_fline;
	reg  [ 1:0] v_fcp;
	reg  [15:0] v_red;
	always @(posedge VCLK) begin
		tgl_sync <= {tgl_sync[1:0], shadow_tgl};
		en_sync <= {en_sync[1:0], ENABLE};
		if (tgl_sync[2] != tgl_sync[1]) begin	// the copies are stable for a whole field after the toggle
			v_lates <= s_lates;
			v_tmax <= s_tmax;
			v_stale <= s_stale;
			v_pmax <= s_pmax;
			v_aflags <= s_aflags;
			v_bflags <= s_bflags;
			v_cmax <= s_cmax;
			v_dmax <= s_dmax;
			v_ew <= s_ew;
			v_es <= s_es;
			v_eb <= s_eb;
			v_fline <= s_fline;
			v_fcp <= s_fcp;
			v_red <= s_red;
		end
	end

	// Rows of 8 lines from line Y0, 10 cells of 16 pixels from pixel X0, on a dark box (under the Screens/cel/fps box)
	localparam [9:0] X0 = 10'd16;
	localparam [9:0] Y0 = 10'd112;

	reg  [ 9:0] x;
	reg  [ 9:0] y;
	reg         hbl_old;
	always @(posedge VCLK) begin
		if (CE_PIX) begin
			hbl_old <= HBL_N;
			if (!HBL_N) x <= '0;
			else if (~&x) x <= x + 10'd1;
			if (!VBL_N) y <= '0;
			else if (hbl_old && !HBL_N && ~&y) y <= y + 10'd1;	// end of an active line
		end
	end

	wire [ 9:0] rx = x - X0;
	wire [ 9:0] ry = y - Y0;
	wire [ 3:0] row = ry[6:3];
	wire [ 2:0] gy = ry[2:0];
	wire [ 3:0] cpos = rx[7:4];
	wire [ 2:0] gx = rx[3:1];
	wire        in_box = x + 10'd1 >= X0 && x <= X0 + 10'd160 && y + 10'd1 >= Y0 && y < Y0 + 10'd80;
	wire        in_area = x >= X0 && x < X0 + 10'd160 && y >= Y0 && y < Y0 + 10'd80;

	// 5 x 7 characters, each row 5 bits, left pixel in bit 4: 0-F, then L T W P (A B C D E F are the hex digits)
	function automatic [4:0] glyph(input [4:0] c, input [2:0] r);
		reg [34:0] g;
		begin
			case (c)
				5'h00: g = 35'b01110_10001_10011_10101_11001_10001_01110;
				5'h01: g = 35'b00100_01100_00100_00100_00100_00100_01110;
				5'h02: g = 35'b01110_10001_00001_00010_00100_01000_11111;
				5'h03: g = 35'b11111_00010_00100_00010_00001_10001_01110;
				5'h04: g = 35'b00010_00110_01010_10010_11111_00010_00010;
				5'h05: g = 35'b11111_10000_11110_00001_00001_10001_01110;
				5'h06: g = 35'b00110_01000_10000_11110_10001_10001_01110;
				5'h07: g = 35'b11111_00001_00010_00100_01000_01000_01000;
				5'h08: g = 35'b01110_10001_10001_01110_10001_10001_01110;
				5'h09: g = 35'b01110_10001_10001_01111_00001_00010_01100;
				5'h0A: g = 35'b01110_10001_10001_11111_10001_10001_10001;
				5'h0B: g = 35'b11110_10001_10001_11110_10001_10001_11110;
				5'h0C: g = 35'b01110_10001_10000_10000_10000_10001_01110;
				5'h0D: g = 35'b11110_10001_10001_10001_10001_10001_11110;
				5'h0E: g = 35'b11111_10000_10000_11110_10000_10000_11111;
				5'h0F: g = 35'b11111_10000_10000_11110_10000_10000_10000;
				5'h10: g = 35'b10000_10000_10000_10000_10000_10000_11111;	// L
				5'h11: g = 35'b11111_00100_00100_00100_00100_00100_00100;	// T
				5'h12: g = 35'b10001_10001_10001_10101_10101_10101_01010;	// W
				default: g = 35'b11110_10001_10001_11110_10000_10000_10000;	// P
			endcase
			glyph = g[34 - 5 * r -: 5];
		end
	endfunction

	// character of the cell: label, blank or digit
	reg  [ 4:0] ch;
	reg         ch_on;
	always_comb begin
		ch = 5'h00;
		ch_on = 1'b0;
		case (row)
			4'd0: case (cpos)
				4'd0: begin ch = 5'h10; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_lates[15:12]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_lates[11: 8]}; ch_on = 1'b1; end
				4'd4: begin ch = {1'b0, v_lates[ 7: 4]}; ch_on = 1'b1; end
				4'd5: begin ch = {1'b0, v_lates[ 3: 0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd1: case (cpos)
				4'd0: begin ch = 5'h11; ch_on = 1'b1; end
				4'd2: begin ch = {2'b00, v_tmax[10:8]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_tmax[ 7:4]}; ch_on = 1'b1; end
				4'd4: begin ch = {1'b0, v_tmax[ 3:0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd2: case (cpos)
				4'd0: begin ch = 5'h12; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_stale[15:12]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_stale[11: 8]}; ch_on = 1'b1; end
				4'd4: begin ch = {1'b0, v_stale[ 7: 4]}; ch_on = 1'b1; end
				4'd5: begin ch = {1'b0, v_stale[ 3: 0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd3: case (cpos)
				4'd0: begin ch = 5'h13; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_pmax[7:4]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_pmax[3:0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd4: case (cpos)
				4'd0: begin ch = 5'h0A; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_aflags[7:4]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_aflags[3:0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd5: case (cpos)
				4'd0: begin ch = 5'h0B; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_bflags[7:4]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_bflags[3:0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd6: case (cpos)
				4'd0: begin ch = 5'h0C; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_cmax[7:4]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_cmax[3:0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd7: case (cpos)
				4'd0: begin ch = 5'h0D; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_dmax[7:4]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_dmax[3:0]}; ch_on = 1'b1; end
				default: ;
			endcase
			4'd8: case (cpos)
				4'd0: begin ch = 5'h0E; ch_on = 1'b1; end
				4'd2: begin ch = {1'b0, v_ew[7:4]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_ew[3:0]}; ch_on = 1'b1; end
				4'd5: begin ch = {1'b0, v_es[7:4]}; ch_on = 1'b1; end
				4'd6: begin ch = {1'b0, v_es[3:0]}; ch_on = 1'b1; end
				4'd8: begin ch = {1'b0, v_eb[7:4]}; ch_on = 1'b1; end
				4'd9: begin ch = {1'b0, v_eb[3:0]}; ch_on = 1'b1; end
				default: ;
			endcase
			default: case (cpos)
				4'd0: begin ch = 5'h0F; ch_on = 1'b1; end
				4'd2: begin ch = {3'b000, v_fline[9:8]}; ch_on = 1'b1; end
				4'd3: begin ch = {1'b0, v_fline[7:4]}; ch_on = 1'b1; end
				4'd4: begin ch = {1'b0, v_fline[3:0]}; ch_on = 1'b1; end
				4'd6: begin ch = {3'b000, v_fcp}; ch_on = 1'b1; end
				default: ;
			endcase
		endcase
	end

	wire [ 4:0] gbits = glyph(ch, gy);
	wire        pix_on = ch_on && gy < 3'd7 && gx < 3'd5 && gbits[3'd4 - gx];
	wire [23:0] ovl = in_area && pix_on ? (v_red[row] ? 24'hFF4040 : 24'hFFFFFF) : 24'h202020;
	assign RGB_OUT = en_sync[2] && in_box ? ovl : RGB_IN;

endmodule
