//============================================================================
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
//  any later version.
//
//  This program is distributed in the hope that it will be useful, but WITHOUT
//  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
//  FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License for
//  more details.
//
//  You should have received a copy of the GNU General Public License along
//  with this program; if not, write to the Free Software Foundation, Inc.,
//  51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
//============================================================================

module emu
(
	//Master input clock
	input         CLK_50M,

	//Async reset from top-level module.
	//Can be used as initial reset.
	input         RESET,

	//Must be passed to hps_io module
	inout  [45:0] HPS_BUS,

	//Base video clock. Usually equals to CLK_SYS.
	output        CLK_VIDEO,

	//Multiple resolutions are supported using different CE_PIXEL rates.
	//Must be based on CLK_VIDEO
	output        CE_PIXEL,

	//Video aspect ratio for HDMI. Most retro systems have ratio 4:3.
	//if VIDEO_ARX[12] or VIDEO_ARY[12] is set then [11:0] contains scaled size instead of aspect ratio.
	output [12:0] VIDEO_ARX,
	output [12:0] VIDEO_ARY,

	output  [7:0] VGA_R,
	output  [7:0] VGA_G,
	output  [7:0] VGA_B,
	output        VGA_HS,
	output        VGA_VS,
	output        VGA_DE,    // = ~(VBlank | HBlank)
	output        VGA_F1,
	output [1:0]  VGA_SL,
	output        VGA_SCALER, // Force VGA scaler
	output        VGA_DISABLE, // analog out is off

	input  [11:0] HDMI_WIDTH,
	input  [11:0] HDMI_HEIGHT,
	output        HDMI_FREEZE,
	output        HDMI_BLACKOUT,
	output        HDMI_BOB_DEINT,

	input   [5:0] LFB_FMT,
	input  [31:0] LFB_BASE,
	input  [11:0] LFB_WIDTH,
	input  [11:0] LFB_HEIGHT,
	input  [13:0] LFB_STRIDE,

`ifdef MISTER_FB
	// Use framebuffer in DDRAM (USE_FB=1 in qsf)
	// FB_FORMAT:
	//    [2:0] : 011=8bpp(palette) 100=16bpp 101=24bpp 110=32bpp
	//    [3]   : 0=16bits 565 1=16bits 1555
	//    [4]   : 0=RGB  1=BGR (for 16/24/32 modes)
	//
	// FB_STRIDE either 0 (rounded to 256 bytes) or multiple of pixel size (in bytes)
	output        FB_EN,
	output  [4:0] FB_FORMAT,
	output [11:0] FB_WIDTH,
	output [11:0] FB_HEIGHT,
	output [31:0] FB_BASE,
	output [13:0] FB_STRIDE,
	input         FB_VBL,
	input         FB_LL,
	output        FB_FORCE_BLANK,

`ifdef MISTER_FB_PALETTE
	// Palette control for 8bit modes.
	// Ignored for other video modes.
	output        FB_PAL_CLK,
	output  [7:0] FB_PAL_ADDR,
	output [23:0] FB_PAL_DOUT,
	input  [23:0] FB_PAL_DIN,
	output        FB_PAL_WR,
`endif
`endif

	output        LED_USER,  // 1 - ON, 0 - OFF.

	// b[1]: 0 - LED status is system status OR'd with b[0]
	//       1 - LED status is controled solely by b[0]
	// hint: supply 2'b00 to let the system control the LED.
	output  [1:0] LED_POWER,
	output  [1:0] LED_DISK,

	// I/O board button press simulation (active high)
	// b[1]: user button
	// b[0]: osd button
	output  [1:0] BUTTONS,

	input         CLK_AUDIO, // 24.576 MHz
	output [15:0] AUDIO_L,
	output [15:0] AUDIO_R,
	output        AUDIO_S,   // 1 - signed audio samples, 0 - unsigned
	output  [1:0] AUDIO_MIX, // 0 - no mix, 1 - 25%, 2 - 50%, 3 - 100% (mono)

	//ADC
	inout   [3:0] ADC_BUS,

	//SD-SPI
	output        SD_SCK,
	output        SD_MOSI,
	input         SD_MISO,
	output        SD_CS,
	input         SD_CD,

	//High latency DDR3 RAM interface
	//Use for non-critical time purposes
	output        DDRAM_CLK,
	input         DDRAM_BUSY,
	output  [7:0] DDRAM_BURSTCNT,
	output [28:0] DDRAM_ADDR,
	input  [63:0] DDRAM_DOUT,
	input         DDRAM_DOUT_READY,
	output        DDRAM_RD,
	output [63:0] DDRAM_DIN,
	output  [7:0] DDRAM_BE,
	output        DDRAM_WE,

	//SDRAM interface with lower latency
	output        SDRAM_CLK,
	output        SDRAM_CKE,
	output [12:0] SDRAM_A,
	output  [1:0] SDRAM_BA,
	inout  [15:0] SDRAM_DQ,
	output        SDRAM_DQML,
	output        SDRAM_DQMH,
	output        SDRAM_nCS,
	output        SDRAM_nCAS,
	output        SDRAM_nRAS,
	output        SDRAM_nWE,

`ifdef MISTER_DUAL_SDRAM
	//Secondary SDRAM
	//Set all output SDRAM_* signals to Z ASAP if SDRAM2_EN is 0
	input         SDRAM2_EN,
	output        SDRAM2_CLK,
	output [12:0] SDRAM2_A,
	output  [1:0] SDRAM2_BA,
	inout  [15:0] SDRAM2_DQ,
	output        SDRAM2_nCS,
	output        SDRAM2_nCAS,
	output        SDRAM2_nRAS,
	output        SDRAM2_nWE,
`endif

	input         UART_CTS,
	output        UART_RTS,
	input         UART_RXD,
	output        UART_TXD,
	output        UART_DTR,
	input         UART_DSR,

	// Open-drain User port.
	// 0 - D+/RX
	// 1 - D-/TX
	// 2..6 - USR2..USR6
	// Set USER_OUT to 1 to read from USER_IN.
	input   [6:0] USER_IN,
	output  [6:0] USER_OUT,

	input         OSD_STATUS
);

	assign ADC_BUS  = 'Z;
	assign {UART_RTS, UART_TXD, UART_DTR} = 0;
	assign BUTTONS   = {1'b0,osd_btn};
	assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
	
	assign AUDIO_S = 1;
	assign AUDIO_MIX = 0;
	assign HDMI_FREEZE = 0;
	assign HDMI_BLACKOUT = 0;
	assign HDMI_BOB_DEINT = 0;
	
	assign LED_DISK  = 0;
	assign LED_POWER = 0;
	assign LED_USER  = bios_download;
	assign VGA_SCALER= 0;
	assign VGA_DISABLE = 0;
	
//	assign {SDRAM2_DQ, SDRAM2_CLK,SDRAM2_A,SDRAM2_BA,SDRAM2_nCS,SDRAM2_nCAS,SDRAM2_nRAS,SDRAM2_nWE} = 'Z;
	
	///////////////////////  CLOCK/RESET  ///////////////////////////////////
	wire clk_sys, clk_mem, locked;

	pll pll
	(
		.refclk(CLK_50M),
		.rst(0),
		.outclk_0(clk_sys),
		.outclk_1(clk_mem),
		.outclk_2(),
		.locked(locked)
	);

	wire clk_vid;
	pll2 pll2
	(
		.refclk(CLK_50M),
		.rst(0),
		.outclk_0(clk_vid),
		.reconfig_to_pll(reconfig_to_pll),
		.reconfig_from_pll(reconfig_from_pll), 
		.locked()
	);
	
	wire [63:0] reconfig_to_pll;
	wire [63:0] reconfig_from_pll;
	wire        cfg_waitrequest;
	reg         cfg_write;
	reg   [5:0] cfg_address;
	reg  [31:0] cfg_data;
	
	pll_cfg pll_cfg
	(
		.mgmt_clk(CLK_50M),
		.mgmt_reset(0),
		.mgmt_waitrequest(cfg_waitrequest),
		.mgmt_read(0),
		.mgmt_readdata(),
		.mgmt_write(cfg_write),
		.mgmt_address(cfg_address),
		.mgmt_writedata(cfg_data),
		.reconfig_to_pll(reconfig_to_pll),
		.reconfig_from_pll(reconfig_from_pll)
	);

	always @(posedge CLK_50M) begin
		reg pald = 0, pald2 = 0;
		reg resd = 0, resd2 = 0;
		reg [2:0] state = 0;

		pald  <= 0;//PAL;
		pald2 <= pald;
		
		resd  <= reset;
		resd2 <= resd;
	
		if (pald2 != pald || (resd && !resd2)) state <= 1;
	
		cfg_write <= 0;
		if (!cfg_waitrequest) begin
			if (state) state <= state + 1'd1;
			case (state)
				1: begin
						cfg_address <= 0;
						cfg_data <= 0;
						cfg_write <= 1;
					end
				3: begin
						cfg_address <= 5;
						cfg_data <= !pald2 ? 32'h00020504 : 32'h00020403;
						cfg_write <= 1;
					end
				5: begin
						cfg_address <= 7;
						cfg_data <= !pald2 ? 32'hD61AA39A : 32'h428F5C29;
						cfg_write <= 1;
					end
				7: begin
						cfg_address <= 2;
						cfg_data <= 0;
						cfg_write <= 1;
					end
			endcase
		end
	end 

	
	///////////////////////////////////////////////////
	
	// Status Bit Map:
	//             Upper                             Lower              
	// 0         1         2         3          4         5         6   
	// 01234567890123456789012345678901 23456789012345678901234567890123
	// 0123456789ABCDEFGHIJKLMNOPQRSTUV 0123456789ABCDEFGHIJKLMNOPQRSTUV
	// X     XXXX  XXXXXXXXXXX          XXXXXXXXXXXXXXXXXXXXXX          
	
	`include "build_id.v"
	localparam CONF_STR = {
		"3DO;;",
		"S0,CUEISO,Insert Disk;",
		"FS2,BIN,Load bios;",
		"-;",
		"OFG,Region,BIOS,NTSC,PAL;",

		"-;",
		"D0RC,Load Backup RAM;",
		"D0RD,Save Backup RAM;",
		"D0OE,Autosave,Off,On;",
		
		"-;",
		"P1,Audio & Video;",
		"P1O67,Scale,Normal,V-Integer,Narrower HV-Integer,Wider HV-Integer;",
		"P1O89,Vertical Crop,Disabled,216p(5x),224p;",
	
		"P2,Input;",
		"P2O[34:32],Gamepads,1,2,3,4,None;",
		"H5P2O[58:56],Light gun,Off,Mouse,USB gun,2 USB guns,USB gun+mouse,SNAC GunCon,2 SNAC GunCons,SNAC Saturn gun;",
		"H3P2O[45:44],Crosshair,Small,Medium,Big,None;",
		"H4P2O[47],Gun sensor,Ideal,Picture;",
		"H6P2O[52:48],GunCon X adjust (px),0,+2,+4,+6,+8,+10,+12,+14,+16,+18,+20,+22,+24,+26,+28,+30,-32,-30,-28,-26,-24,-22,-20,-18,-16,-14,-12,-10,-8,-6,-4,-2;",
		"HAP2O[63:59],Saturn X adjust (px),0,+2,+4,+6,+8,+10,+12,+14,+16,+18,+20,+22,+24,+26,+28,+30,-32,-30,-28,-26,-24,-22,-20,-18,-16,-14,-12,-10,-8,-6,-4,-2;",
		"H1P2O[35],Flightstick,Off,On;",
		"H2P2O[36],3DO mouse,Off,On;",
		"H8P2O[38:37],Arcade control,Off,Trackball;",
		"H7P2O[39],Arcade service,Off,On;",
		"P2O[54],Show controllers,Off,On;",
		"H4P2-;",
		"H9P2-,Press the gamepad first.;",
		"H4P2-,Wrong order? Go back then;",
		"H4P2-,press Right: System page;",
		"H4P2-,> Reset player assignment;",

		"P3,Hardware;",
		"P3OJ,Video mode,240p,480i(original);",
		"P3OKL,Sysmem (DRAM+VRAM),2MB+1MB,4MB+1MB,8MB+1MB;",

		"P4,Debug;",
		"P4OH,H Interpolation,Off,On;",
		"P4OI,V Interpolation,Off,On;",
		"P4OM,Pause meter,Off,On;",
		"P4O[53],Screens/cel/fps,Off,On;",
		"P4O[55],Line check,Off,On;",
		
		"-;",
		"R0,Reset;",
		"J1,A,B,C,P,X,R,L,T/Start,Coin;",
		"jn,A,B,X,Start,Select,R,L,L2,R2;",
		"jp,A,B,X,Start,Select,R,L,L2,R2;",
		"V,v",`BUILD_DATE
	};

	wire [63:0] status;
	wire [15:0] status_menumask = {5'd0,~gun_sat,hint_mask,~gun_off,~arcade_on,~gun_snac,arcade_on,sensor_mask,gun_off,mouse_mask,stick_mask,~bk_ena};
	
	wire  [1:0] buttons;
	wire [15:0] joystick_0,joystick_1,joystick_2,joystick_3,joystick_4,joystick_5;
	wire [15:0] joy2_a,joy3_a,joy4_a,joy5_a;	//left sticks of players 3-6 ({y, x}): a USB gun after the pads
	wire  [7:0] joy0_x0,joy0_y0,joy0_x1,joy0_y1,joy1_x0,joy1_y0,joy1_x1,joy1_y1;
	wire        ioctl_download;
	wire        ioctl_wr;
	wire [24:0] ioctl_addr;
	wire [15:0] ioctl_data;
	wire  [7:0] ioctl_index;
	reg         ioctl_wait = 0;
	
	reg  [31:0] sd_lba = '0;
	reg         sd_rd = 0;
	reg         sd_wr = 0;
	wire        sd_ack;
	wire  [7:0] sd_buff_addr;
	wire [15:0] sd_buff_dout;
	wire [15:0] sd_buff_din;
	wire        sd_buff_wr;
	wire        img_mounted;
	wire        img_readonly;
	wire [63:0] img_size;
	
	wire        forced_scandoubler;
	wire [10:0] ps2_key;
	wire [24:0] ps2_mouse;
	
	wire [35:0] EXT_BUS;
	
	wire [21:0] gamma_bus;
	wire [15:0] sdram_sz;
	
	hps_io #(.CONF_STR(CONF_STR), .WIDE(1)) hps_io
	(
		.clk_sys(clk_sys),
		.HPS_BUS(HPS_BUS),
	
		.joystick_0(joystick_0),
		.joystick_1(joystick_1),
		.joystick_2(joystick_2),
		.joystick_3(joystick_3),
		.joystick_4(joystick_4),
		.joystick_5(joystick_5),
		.joystick_l_analog_0({joy0_y0, joy0_x0}),
		.joystick_l_analog_1({joy1_y0, joy1_x0}),
		.joystick_l_analog_2(joy2_a),
		.joystick_l_analog_3(joy3_a),
		.joystick_l_analog_4(joy4_a),
		.joystick_l_analog_5(joy5_a),
		.joystick_r_analog_0({joy0_y1, joy0_x1}),
		.joystick_r_analog_1({joy1_y1, joy1_x1}),
	
		.buttons(buttons),
		.forced_scandoubler(forced_scandoubler),
		.new_vmode(new_vmode),
	
		.status(status),
		.status_in(status),
		.status_set(0),
		.status_menumask(status_menumask),
	
		.ioctl_download(ioctl_download),
		.ioctl_index(ioctl_index),
		.ioctl_wr(ioctl_wr),
		.ioctl_addr(ioctl_addr),
		.ioctl_dout(ioctl_data),
		.ioctl_wait(ioctl_wait),
	
		.sd_lba('{sd_lba}),
		.sd_rd(sd_rd),
		.sd_wr(sd_wr),
		.sd_ack(sd_ack),
		.sd_buff_addr(sd_buff_addr),
		.sd_buff_dout(sd_buff_dout),
		.sd_buff_din('{sd_buff_din}),
		.sd_buff_wr(sd_buff_wr),
		.img_mounted(img_mounted),
		.img_readonly(img_readonly),
		.img_size(img_size),
	
		.gamma_bus(gamma_bus),
		.sdram_sz(sdram_sz),
	
		.ps2_key(ps2_key),
		.ps2_mouse(ps2_mouse),
	
		.EXT_BUS(EXT_BUS)
	);
	
	wire bios_download = ioctl_download & (ioctl_index[5:2] == 4'b0000 && ioctl_index[1:0] != 2'h3);
	wire kanji_download = ioctl_download & (ioctl_index[5:2] == 4'b0000 && ioctl_index[1:0] == 2'h3);
	wire cdd_data_download = ioctl_download & (ioctl_index[5:2] == 4'b0010);
	wire cdd_info_download = ioctl_download & (ioctl_index[5:2] == 4'b0011);
	wire save_download = ioctl_download & (ioctl_index[5:2] == 4'b0001);
	
	reg osd_btn = 0;
//	always @(posedge clk_sys) begin
//		integer timeout = 0;
//		reg     has_bootrom = 0;
//		reg     last_rst = 0;
//	
//		if (RESET) last_rst = 0;
//		if (status[0]) last_rst = 1;
//	
//		if (bios_download & ioctl_wr & status[0]) has_bootrom <= 1;
//	
//		if(last_rst & ~status[0]) begin
//			osd_btn <= 0;
//			if(timeout < 24000000) begin
//				timeout <= timeout + 1;
//				osd_btn <= ~has_bootrom;
//			end
//		end
//	end
	
	wire         WDOG_RST;
	reg reset = 1, mem_rst = 1;
	always @(posedge clk_sys) begin
		reg        reset_cond,reset_cond_old;
		reg [12:0] reset_delay = '0;
		
		reset_cond = RESET | status[0] | buttons[1] | WDOG_RST;
		reset_cond_old <= reset_cond;
		if (reset_cond && !reset_cond_old) reset_delay <= '1;
		else if (reset_delay) reset_delay <= reset_delay - 13'd1;
		
		reset   <= reset_cond | |reset_delay | bios_download | kanji_download;
		mem_rst <= reset_cond | |reset_delay;
	end	
	
	//A watchdog reset restarts the console with the disc that is in the drive
	reg wdog_hold = 0;
	always @(posedge clk_sys) begin
		if (WDOG_RST) wdog_hold <= 1;
		else if (!reset) wdog_hold <= 0;
	end
	

`ifdef DEBUG
`define USE_BRAM_BLOCKS_FOR_VRAM 0
`else
`define USE_BRAM_BLOCKS_FOR_VRAM 1
`endif

	reg          PAL = 0;
	always @(posedge clk_sys) begin
		reg  [31: 0] cs;
		reg bios_download_old;
		reg bios_pal = 0;
	
		bios_download_old <= bios_download;
		
		if (bios_download && !bios_download_old) begin
			cs <= '0;
		end 
		
		if (bios_download && ioctl_wr) begin
			cs <= cs + {16'h0000,ioctl_data};
		end
		if (!bios_download && bios_download_old) begin
			bios_pal <= (cs == 32'hD63EC5E9 || //Panasonic FZ-1 (E)
			             cs == 32'hD5CFD1C5);  //Panasonic FZ-1 (E) (unencrypted)
		end 
		
		case (status[16:15])
			2'h0: PAL <= bios_pal;
			2'h1: PAL <= 0;
			default: PAL <= 1;
		endcase
	end
	
	reg new_vmode;
	always @(posedge clk_sys) begin
		reg old_pal;
		int to;
		
		if(!reset) begin
			old_pal <= PAL;
			if(old_pal != PAL) to <= 5000000;
		end
		else to <= 5000000;
		
		if(to) begin
			to <= to - 1;
			if(to == 1) new_vmode <= ~new_vmode;
		end
	end

	//No block-RAM windows to place for each game: the whole VRAM is in the SDRAM.
	//The DSP stops with the console only in the five games that decode their videos with it (upstream issue #2), as in the
	//official core. In every other game it runs on while the console waits for its memory, as on a real 3DO, where nothing
	//stops: the sample clock never stops, so a DSP stopped with the console (vsd49 to vsd66, all games) lost part of each
	//sample's time and, in busy scenes, the end of some samples: the sound crackled (Space Hulk menu, 2026-12-09).
	reg          NEED_DSP_PAUSE = 0;
	reg          disc_new = 0;	//disc info received, setting not applied yet
	always @(posedge clk_sys) begin
		reg [31: 0] msf,id;
	
		if (cdd_info_download && ioctl_wr) begin
			if (ioctl_addr == 25'h004) msf[31:16] <= {ioctl_data[7:0],ioctl_data[15:8]};
			if (ioctl_addr == 25'h006) msf[15: 0] <= {ioctl_data[7:0],ioctl_data[15:8]};
			if (ioctl_addr == 25'h458) id[31:16] <= {ioctl_data[7:0],ioctl_data[15:8]};
			if (ioctl_addr == 25'h45A) id[15: 0] <= {ioctl_data[7:0],ioctl_data[15:8]};
			if (ioctl_addr == 25'h480) disc_new <= 1;
		end
		
		//The setting of a disc applies from a console reset on: at once for a disc loaded with a reset, at the next reset for a
		//disc swapped while the console runs (the boot ROM restarts the console through the watchdog when the title does not
		//accept another disc)
		if (disc_new && reset) begin
			disc_new <= 0;
			NEED_DSP_PAUSE <= id == 32'h25609184 ||                          //Blade Force (US)
			                  (id == 32'h043DCD69 && msf == 32'h69026900) || //Decathlon (US) (Unl)
			                  id == 32'h0A9B739E ||                          //Killing Time (US) (RE1)
			                  id == 32'h06065D10 ||                          //Snow Job Starring Tracy Scoggins (US)
			                  id == 32'h3AC732DE;                            //BattleSport (USA) (Beta) (1995-09-22)
		end
	end
	//The debug overlay still takes window offsets: with VRAM_SDRAM it shows every VRAM address in cyan.
	wire [ 3: 0] BRAM4_OFFS = 4'h0, BRAM2_OFFS = 4'h4, BRAM1_OFFS = 4'h6;
	
	wire [23: 2] LA;
	wire         LRAS0_N;
	wire         LRAS2_N;
	wire         LRAS3_N;
	wire         LCAS_N;
	wire [ 1: 0] LWE_N;
	wire         LOE_N;
	wire         LDSF;
	wire         LSC;
	wire         LQSF;
	wire [ 3: 0] LCODE;
	wire         CFB_RD;
	wire         SPORT_CPU;
	wire         VRAM_LSPB,VRAM_RSPB;
	wire         VRAM_SP_BUSY = VRAM_LSPB | VRAM_RSPB;	//the VRAM is busy with a copy or a flash write of the CPU
	wire [23: 2] RA;
	wire         RRAS0_N;
	wire         RRAS2_N;
	wire         RRAS3_N;
	wire         RCAS_N;
	wire [ 1: 0] RWE_N;
	wire         ROE_N;
	wire         RDSF;
	wire         RSC;
	wire         RQSF;
	wire [ 3: 0] RCODE;
	wire [31: 0] RAM_DI;
	wire [31: 0] RAM_DO;
	
	wire         PBDIN;
	wire         PBDOUT;
	wire         PBCLK;
	
	wire [19: 0] PA;
	wire [31: 0] PDI;
	wire [ 7: 0] PDO;
	wire         ROMCS_N;
	wire         SRAMW_N;
	wire         SRAMR_N;
	
	wire         ROM_SEL;
	
	wire [ 7: 0] CDDI;
	wire [ 7: 0] CDDO;
	wire         CDEN_N;
	wire         CDCMD_N;
	wire         CDHWR_N;
	wire         CDHRD_N;
	wire         CDRST_N;
	wire         CDSTEN_N;
	wire         CDDTEN_N;
	wire         CDMDCHG;
	wire [15: 0] CDCRC;
	
	wire [31: 0] VRAM_SQ;
	wire         VRAM_LSRDY,VRAM_RSRDY;
	wire         P3DO_FIELD;
	wire         P3DO_DISP_DMA;	//fix_disp: MADAM's display DMA is asked for or running
	wire         P3DO_DISP_BUS;	//fix_disp2: MADAM's bus is in a display DMA state
	wire         P3DO_VID_LINE;	//fix_late: MADAM shifts the video words of a line
	wire         P3DO_VID_PFL;	//fix_late: 1: LSC on the even video counts of the line
	wire         P3DO_REF_BUS;	//fix_ref: MADAM's bus is in a memory refresh cycle
	wire         vsd_con_wait;	//fix_disp: the console waits for the memory (pause_mem)
	
	wire [ 7: 0] R, G, B;
	wire         HS_N,VS_N;
	wire         DCLK;
	wire         HBL_N, VBL_N;
	
	wire         MCLK_CE;

	wire [31:0] in_clk = 50000000;
	
	bit CLK_DIV;
	always @(posedge clk_sys) 
		CLK_DIV <= ~CLK_DIV;
	wire CE_R =  CLK_DIV;
	wire CE_F = ~CLK_DIV;
		
	wire SYS_CE_R = CE_R;
	wire SYS_CE_F = CE_F;
	
	wire VCE;	//Video clock
	CEGen VCE_CEGen
	(
		.CLK(clk_sys),
		.RST_N(1),
		.IN_CLK(in_clk),
		.IN_CE(1),
		.OUT_CLK(/*!PAL ?*/ 24545400 /*: 29500000*/),
		.CE(VCE)
	);
	
	wire ACLK_CE;	//Audio clock
	CEGen AUD_CEGen
	(
		.CLK(clk_sys),
		.RST_N(1),
		.IN_CLK(in_clk),
		.IN_CE(1),
		.OUT_CLK(16880794),	//FZ-10: 43960.4 Hz words (ACLK / 384), 0.317 % below 44100 against video and system timer
		.CE(ACLK_CE)
	);
	
	reg POWER_ON;
	always @(posedge clk_sys) begin
		if (reset) POWER_ON <= 1;
		else if (CE_R) POWER_ON <= 0;
	end
	
	wire        dbg_spron, dbg_vcurr_stb;	//debug overlay (debug_info.sv)
	wire [10:0] dbg_ls_t;	//Debug > Line check
	wire        dbg_ls_stb, dbg_ls_late, lc_stale_l, lc_stale_r;
	wire        lc_rb_l, lc_rb_r;	//Debug > Line check v6
	wire [ 1:0] lc_cp_l, lc_cp_r;
	wire [ 9:0] dbg_vcnt;
	wire        dbg_ls_run;	//Debug > Line check v5
	wire [23:0] dbg_wbase, dbg_vcurr;
	P3DO p3do
	(
		.RST_N(~reset),
		.CLK(clk_sys),
		.VCLK(clk_vid),
		.EN(1),
		.PAUSE(pause),
		.DSP_PAUSE(pause & NEED_DSP_PAUSE),
		
		.PAL(PAL),
		
		.CE_F(SYS_CE_F),
		.CE_R(SYS_CE_R),
		
		.PON(POWER_ON),
				
		.LA(LA),
		.LRAS0_N(LRAS0_N),
		.LRAS2_N(LRAS2_N),
		.LRAS3_N(LRAS3_N),
		.LCAS_N(LCAS_N),
		.LWE_N(LWE_N),
		.LOE_N(LOE_N),
		.LDSF(LDSF),
		.LSC(LSC),
		.LQSF(LQSF),
		.LCODE(LCODE),
		.CFB_RD(CFB_RD),
		.SPORT_CPU(SPORT_CPU),
		.VRAM_SP_BUSY(VRAM_SP_BUSY),
		.RA(RA),
		.RRAS0_N(RRAS0_N),
		.RRAS2_N(RRAS2_N),
		.RRAS3_N(RRAS3_N),
		.RCAS_N(RCAS_N),
		.RWE_N(RWE_N),
		.ROE_N(ROE_N),
		.RDSF(RDSF),
		.RSC(RSC),
		.RQSF(RQSF),
		.RCODE(RCODE),
		.DI(RAM_DI),
		.DO(RAM_DO),
		
		.PBDIN(PBDIN),
		.PBDOUT(PBDOUT),
		.PBCLK(PBCLK),
			
		.PA(PA),
		.PDI(PDI),
		.PDO(PDO),
		.ROMCS_N(ROMCS_N),
		.SRAMW_N(SRAMW_N),
		.SRAMR_N(SRAMR_N),
		
		.ROM_SEL(ROM_SEL),
		.WDOG_RST(WDOG_RST),
		
		.CDDI(CDDI),
		.CDDO(CDDO),
		.CDEN_N(CDEN_N),
		.CDCMD_N(CDCMD_N),
		.CDHWR_N(CDHWR_N),
		.CDHRD_N(CDHRD_N),
		.CDRST_N(CDRST_N),
		.CDSTEN_N(CDSTEN_N),
		.CDDTEN_N(CDDTEN_N),
		.CDMDCHG(CDMDCHG),
		
		.S(VRAM_SQ),
		.SRDY(VRAM_LSRDY & VRAM_RSRDY),
		
		.FIELD(P3DO_FIELD),
		.DISP_DMA(P3DO_DISP_DMA),
		.DISP_BUS(P3DO_DISP_BUS),
		.VID_LINE(P3DO_VID_LINE),	//fix_late
		.VID_PFL(P3DO_VID_PFL),	//fix_late
		.REF_BUS(P3DO_REF_BUS),
		
		.VCE(VCE),
		.RGB({R,G,B}),
		.HS_N(HS_N),
		.VS_N(VS_N),
		.HBLK_N(HBL_N),
		.VBLK_N(VBL_N),
		.DCLK(DCLK),
		
		.ACLK_CE(ACLK_CE),
		.AUDIOL(AUDIO_L),
		.AUDIOR(AUDIO_R),
		
		.MCLK_CE(MCLK_CE),
		
		.HINTREPOL_DISABLE(~status[17]),
		.VINTREPOL_DISABLE(~status[18]),
		.SCRN_EN(SCRN_EN[2:0]),
		.DBG_EXT(DBG_EXT),
		.DBG_SPRON(dbg_spron),
		.DBG_WBASE(dbg_wbase),
		.DBG_VCURR(dbg_vcurr),
		.DBG_VCURR_STB(dbg_vcurr_stb),
		.DBG_LS_T(dbg_ls_t),	//Debug > Line check
		.DBG_LS_STB(dbg_ls_stb),
		.DBG_LS_LATE(dbg_ls_late),
		.DBG_LS_RUN(dbg_ls_run),
		.DBG_VCNT(dbg_vcnt)
	);
	
	P3DO_CDROM cdrom
	(
		.RST_N(~reset),
		.CLK(clk_sys),
		.EN(1),
		
		.CE(CE_R),
		
		.CDDI(CDDO),
		.CDDO(CDDI),
		.CDEN_N(CDEN_N),
		.CDCMD_N(CDCMD_N),
		.CDHWR_N(CDHWR_N),
		.CDHRD_N(CDHRD_N),
		.CDRST_N(CDRST_N),
		.CDSTEN_N(CDSTEN_N),
		.CDDTEN_N(CDDTEN_N),
		.CDMDCHG(CDMDCHG),
		
		.CDD_DATA(ioctl_data),
		.CDD_WR(ioctl_wr),
		.CDD_DTEN(cdd_data_download),
		.CDD_DIEN(cdd_info_download),
	
		.EXT_BUS(EXT_BUS),
		
		.TRAY_OPEN(1'b0),
		.HOLD_DISC(wdog_hold | WDOG_RST)
	);
	
	
	wire [2:0] pad_sel = status[34:32] >= 3'd4 ? 3'd0 : status[34:32] + 3'd1;
	wire [1:0] arcade_sel = status[38:37];
	wire arcade_on = |arcade_sel;

	//Light guns: in the chain after the pads (a Gamegun is plugged into a pad); the flightstick and the mouse are off with them
	//menu_b (2026-11-24): one option; the pads take players 1, 2... in order, a USB gun the player after the pads (gun 2 the
	//next one), as the flightstick; the mouse is never a player. 0 off, 1 mouse, 2 USB gun, 3 2 USB guns, 4 USB gun + mouse,
	//5 SNAC GunCon, 6 2 SNAC GunCons, 7 SNAC Saturn gun (satgun_patch)
	wire [2:0] gun_mode = arcade_on ? 3'd0 : status[58:56];
	wire [1:0] gun_num = gun_mode == 3'd0 ? 2'd0 : gun_mode == 3'd3 || gun_mode == 3'd4 || gun_mode == 3'd6 ? 2'd2 : 2'd1;
	wire gun_off = gun_num == 2'd0;
	wire gun_snac = gun_mode == 3'd5 || gun_mode == 3'd6;	//PlayStation GunCons on the SNAC port
	wire gun_sat = gun_mode == 3'd7;	//Sega Saturn gun on the SNAC port (one: the Saturn adapter has one Saturn port)
	wire gun1_mouse = gun_mode == 3'd1;	//gun 1 aimed with the mouse
	wire gun2_mouse = gun_mode == 3'd4;	//gun 2 aimed with the mouse
	wire gun_sense = status[47] && !gun_snac;	//the emulated guns see only the lit places of the picture
	wire stick_mask = ~(pad_sel <= 3'd1 && !arcade_sel) | ~gun_off;
	wire mouse_mask = ~(pad_sel <= 3'd2 && !arcade_sel) | ~gun_off;
	wire sensor_mask = gun_off | gun_snac | gun_sat;	//menu: Gun sensor only for the guns the core aims
	wire hint_mask = sensor_mask | pad_sel == 3'd0;	//menu: "Press the gamepad first." only with a pad and a mouse or USB gun

	//the pads take players 1, 2... in order; the USB guns the players after the pads
	wire [12:0] pad_joy0 = joystick_0[12:0], pad_joy1 = joystick_1[12:0], pad_joy2 = joystick_2[12:0], pad_joy3 = joystick_3[12:0];
	reg  [ 7:0] gj0_x, gj0_y, gj1_x, gj1_y;	//left sticks of the players of USB guns 1 and 2
	reg  [ 2:0] gj0_btn, gj1_btn;	//their trigger (A), reload (B), calibration (C)
	always_comb begin
		case (pad_sel)
			3'd0:    begin {gj0_y,gj0_x} = {joy0_y0,joy0_x0}; {gj1_y,gj1_x} = {joy1_y0,joy1_x0}; gj0_btn = joystick_0[6:4]; gj1_btn = joystick_1[6:4]; end
			3'd1:    begin {gj0_y,gj0_x} = {joy1_y0,joy1_x0}; {gj1_y,gj1_x} = joy2_a;            gj0_btn = joystick_1[6:4]; gj1_btn = joystick_2[6:4]; end
			3'd2:    begin {gj0_y,gj0_x} = joy2_a;            {gj1_y,gj1_x} = joy3_a;            gj0_btn = joystick_2[6:4]; gj1_btn = joystick_3[6:4]; end
			3'd3:    begin {gj0_y,gj0_x} = joy3_a;            {gj1_y,gj1_x} = joy4_a;            gj0_btn = joystick_3[6:4]; gj1_btn = joystick_4[6:4]; end
			default: begin {gj0_y,gj0_x} = joy4_a;            {gj1_y,gj1_x} = joy5_a;            gj0_btn = joystick_4[6:4]; gj1_btn = joystick_5[6:4]; end
		endcase
	end

	//GunCons on the SNAC port (PlayStation adapter): they time the beam on a CRT with the composite sync sent on pin 6
	wire [5:0] gc_user_out;
	wire [9:0] gc0_x, gc1_x;
	wire [7:0] gc0_y, gc1_y;
	wire       gc0_on, gc1_on;
	wire [2:0] gc0_btn, gc1_btn;
	P3DO_GUNCON guncon
	(
		.CLK(clk_sys),
		.RST(reset),
		.ENABLE(gun_snac),
		.VBL_N(VBL_N),
		.XADJ(status[52:48]),	//GunCon X adjust: 2 pixels a step
		.USER_IN(USER_IN),
		.USER_OUT(gc_user_out),
		.PRESENT(),
		.AIM0_X(gc0_x),
		.AIM0_Y(gc0_y),
		.AIM0_ON(gc0_on),
		.BTN0(gc0_btn),
		.AIM1_X(gc1_x),
		.AIM1_Y(gc1_y),
		.AIM1_ON(gc1_on),
		.BTN1(gc1_btn)
	);
	reg gc_csync;
	always @(posedge clk_vid) gc_csync <= VGA_HS ^ VGA_VS;
	assign USER_OUT = gun_snac ? {~gc_csync, gc_user_out} : gun_sat ? 7'h7F : 7'd0;

	//Sega Saturn gun on the SNAC port (Saturn adapter): the core notes where its beam is when the gun sees light
	//(rtl/satgun.sv); its place goes to the 3DO gun as the picture sensor's (SENSE), its trigger is the 3DO trigger,
	//its Start the calibration button; a shot where it sees nothing (off the screen) reloads, as with a real gun.
	//SAT_DLY0: dots from the crosshair stage to TH low inside the core (simulator); the gun's own time is left to
	//Saturn X adjust (2 pixels, 4 dots a step), measured on the CRT as GunCon X adjust
	localparam [10:0] SAT_DLY0 = 11'd2;
	wire [10:0] sat_dly = SAT_DLY0 - {{4{status[63]}}, status[63:59], 2'b00};
	wire        sat_lit, sat_trig, sat_start;
	wire [ 9:0] sat_x;
	wire [ 7:0] sat_y;
	wire [ 4:0] sat_n;
	P3DO_SATGUN satgun
	(
		.CLK(clk_sys),
		.ENABLE(gun_sat),
		.USER_IN(USER_IN),
		.DLY(sat_dly),
		.LIT(sat_lit),
		.LIT_X(sat_x),
		.LIT_Y(sat_y),
		.LIT_N(sat_n),
		.TRIGGER(sat_trig),
		.START(sat_start),
		.PRESENT(),
		.VCLK(clk_vid),
		.CE_PIX(DCLK),
		.HBL_N(HBL_N),
		.VBL_N(VBL_N)
	);
	wire [ 8:0] sat_aim_y = {1'b0, sat_y} + {5'd0, sat_n[4:1]};	//aim (crosshair): the middle of the lines it saw
	wire [ 7:0] sat_aim_y8 = sat_aim_y > 9'd239 ? 8'd239 : sat_aim_y[7:0];

	//trigger A, reload (off-screen shot) B, calibration button C; mouse: left, right, middle; GunCon: trigger, B, A
	wire [39:0] gun0_data, gun1_data;
	wire [ 9:0] gun0_x, gun1_x;
	wire [ 7:0] gun0_y, gun1_y;
	wire        gun0_on, gun1_on;
	wire        gunv_lit0, gunv_lit1;	//picture sensors (P3DO_GUN_VIDEO)
	wire [ 9:0] gunv_lit0_x, gunv_lit1_x;
	wire [ 7:0] gunv_lit0_y, gunv_lit1_y;
	wire [ 4:0] gunv_lit0_n, gunv_lit1_n;
	P3DO_LIGHTGUN gun0
	(
		.CLK(clk_sys),
		.RST(reset),
		.PAL(PAL),
		.MOUSE_MODE(gun1_mouse),
		.EXT_MODE(gun_snac | gun_sat),
		.JOY_X(gj0_x),
		.JOY_Y(gj0_y),
		.JOY_TRIGGER(gj0_btn[0]),
		.JOY_RELOAD(gj0_btn[1]),
		.JOY_CALIB(gj0_btn[2]),
		.PS2_MOUSE(ps2_mouse),
		.EXT_X(gun_sat ? sat_x : gc0_x),
		.EXT_Y(gun_sat ? sat_aim_y8 : gc0_y),
		.EXT_ON(gun_sat ? sat_lit : gc0_on),
		.EXT_TRIGGER(gun_sat ? sat_trig : gc0_btn[0]),
		.EXT_RELOAD(gun_sat ? 1'b0 : gc0_btn[2]),
		.EXT_CALIB(gun_sat ? sat_start : gc0_btn[1]),
		.SENSE(gun_sense | gun_sat),
		.LIT(gun_sat ? sat_lit : gunv_lit0),
		.LIT_X(gun_sat ? sat_x : gunv_lit0_x),
		.LIT_Y(gun_sat ? sat_y : gunv_lit0_y),
		.LIT_N(gun_sat ? sat_n : gunv_lit0_n),
		.DATA(gun0_data),
		.AIM_X(gun0_x),
		.AIM_Y(gun0_y),
		.AIM_ON(gun0_on)
	);
	P3DO_LIGHTGUN gun1
	(
		.CLK(clk_sys),
		.RST(reset),
		.PAL(PAL),
		.MOUSE_MODE(gun2_mouse),
		.EXT_MODE(gun_snac),
		.JOY_X(gj1_x),
		.JOY_Y(gj1_y),
		.JOY_TRIGGER(gj1_btn[0]),
		.JOY_RELOAD(gj1_btn[1]),
		.JOY_CALIB(gj1_btn[2]),
		.PS2_MOUSE(ps2_mouse),
		.EXT_X(gc1_x),
		.EXT_Y(gc1_y),
		.EXT_ON(gc1_on),
		.EXT_TRIGGER(gc1_btn[0]),
		.EXT_RELOAD(gc1_btn[2]),
		.EXT_CALIB(gc1_btn[1]),
		.SENSE(gun_sense),
		.LIT(gunv_lit1),
		.LIT_X(gunv_lit1_x),
		.LIT_Y(gunv_lit1_y),
		.LIT_N(gunv_lit1_n),
		.DATA(gun1_data),
		.AIM_X(gun1_x),
		.AIM_Y(gun1_y),
		.AIM_ON(gun1_on)
	);
	
	HPS2PAD pad
	(
		.RST(reset),
		.CLK(clk_sys),
		
		.CE(CE_R),
		
		.PBDIN(PBDIN),
		.PBDOUT(PBDOUT),
		.PBCLK(PBCLK),
		
		.EXPBDIN(1'b1),
		.EXPBDOUT(),
	
		.PAD_SEL(pad_sel),
		.ARCADE_SEL(arcade_sel),
		.STICK_EN(status[35]&~stick_mask),
		.MOUSE_EN(status[36]&~mouse_mask),
		.ARCADE_SERVICE(status[39]),
		.GUN_NUM(gun_num),
		.GUN0_DATA(gun0_data),
		.GUN1_DATA(gun1_data),
	
		.joystick_0(pad_joy0),
		.joystick_1(pad_joy1),
		.joystick_2(pad_joy2),
		.joystick_3(pad_joy3),
		.joy0_x0(joy0_x0),
		.joy0_y0(joy0_y0),
		.joy0_x1(joy0_x1),
		.joy0_y1(joy0_y1),
		.joy1_x0(joy1_x0),
		.joy1_y0(joy1_y0),
		.joy1_x1(joy1_x1),
		.joy1_y1(joy1_y1),
		.ps2_mouse(ps2_mouse)
	);
	
	
	reg          sdram_init;
	reg  [ 1: 0] sysmem_mode;
	always @(posedge clk_mem) begin
		sdram_init <= status[0];
		sysmem_mode <= status[21:20];
	end
	
	wire [31:0] sdr_dout;
	wire        sdr_rd_wait;
	wire        sdr_row_wait;
	wire        sdr_mem_wait;		//sdr_rd_wait | sdr_row_wait (the two stay for the probes of the simulator)
	sdram sdram1
	(
		.SDRAM_CLK(SDRAM_CLK),
		.SDRAM_A(SDRAM_A),
		.SDRAM_BA(SDRAM_BA),
		.SDRAM_DQ(SDRAM_DQ),
		.SDRAM_DQML(SDRAM_DQML),
		.SDRAM_DQMH(SDRAM_DQMH),
		.SDRAM_nCS(SDRAM_nCS),
		.SDRAM_nWE(SDRAM_nWE),
		.SDRAM_nRAS(SDRAM_nRAS),
		.SDRAM_nCAS(SDRAM_nCAS),
		.SDRAM_CKE(SDRAM_CKE),
		
		.clk(clk_mem),
		.init(sdram_init),
		.sync(MCLK_CE),
	
		.laddr(!LRAS0_N ? {3'b000,LA[19:2]} : sysmem_mode == 2'b10 ? {~LRAS3_N,LA[21:2]} : sysmem_mode == 2'b01 ? {1'b0,LA[21:2]} : {2'b00,~LRAS3_N,LA[19:2]}),
		.lwe  (~LWE_N),
		.lras((sysmem_mode == 2'b01 ? !LRAS2_N : !LRAS2_N || !LRAS3_N) || !LRAS0_N),
		.lvram(!LRAS0_N),
		.lcode(LCODE),
		
		.raddr(!RRAS0_N ? {3'b000,RA[19:2]} : sysmem_mode == 2'b10 ? {~RRAS3_N,RA[21:2]} : sysmem_mode == 2'b01 ? {1'b0,RA[21:2]} : {2'b00,~RRAS3_N,RA[19:2]}),
		.rwe  (~RWE_N),
		.rras((sysmem_mode == 2'b01 ? !RRAS2_N : !RRAS2_N || !RRAS3_N) || !RRAS0_N),
		.rvram(!RRAS0_N),
		.rcode(RCODE),
		.cfb_rd(CFB_RD),
		.rd_wait(sdr_rd_wait),
		.paused(pause),
		.row_wait(sdr_row_wait),
		.mem_wait(sdr_mem_wait),

		.din  (RAM_DO),
		.dout(sdr_dout),
		
		.rfs(!LRAS0_N || !RRAS0_N ),
		
		.v_freeze(vsd_freeze),
		.v_frozen(vsd_pause),
		.v_lreq(vsd_lreq),
		.v_lwe(vsd_lwe),
		.v_laddr(vsd_laddr),
		.v_lcount(vsd_lcount),
		.v_ld(vsd_ld),
		.v_lack(vsd_lack),
		.v_lte(vsd_lte),
		.v_rreq(vsd_rreq),
		.v_rwe(vsd_rwe),
		.v_raddr(vsd_raddr),
		.v_rcount(vsd_rcount),
		.v_rd(vsd_rd),
		.v_rack(vsd_rack),
		.v_rte(vsd_rte),
		.v_q(vsd_q),

		.v_ldirty(vsd_ldirty),
		.v_rdirty(vsd_rdirty),
		.v_lwbq(vsd_lwbq),
		.v_lwbq_row(vsd_lwbq_row),
		.v_rwbq(vsd_rwbq),
		.v_rwbq_row(vsd_rwbq_row),
		.v_lwbp(vsd_lwbp),
		.v_lwbrow(vsd_lwbrow),
		.v_rwbp(vsd_rwbp),
		.v_rwbrow(vsd_rwbrow),
		.v_lcr(vsd_lcr),
		.v_lcr_a(vsd_lcr_a),
		.v_lcr_v(vsd_lcr_v),
		.v_lcr_q(vsd_lcr_q),
		.v_rcr(vsd_rcr),
		.v_rcr_a(vsd_rcr_a),
		.v_rcr_v(vsd_rcr_v),
		.v_rcr_q(vsd_rcr_q)
	);
	
	//The console stops at the end of a memory cycle (the slots of sdram.sv follow them) while the SDRAM serves the VRAM serial port
	wire         vsd_freeze;
	reg          vsd_pause = 0;
	always @(posedge clk_sys) begin
		if (reset) vsd_pause <= 0;
		else if (CE_F) begin
			if (!vsd_freeze) vsd_pause <= 0;
			else if (!MCLK_CE || pause_mem) vsd_pause <= 1;
		end
	end
	wire         vsd_lreq,vsd_lwe,vsd_lack,vsd_lte;
	wire [17: 0] vsd_laddr;
	wire [ 8: 0] vsd_lcount;
	wire [31: 0] vsd_ld;
	wire         vsd_rreq,vsd_rwe,vsd_rack,vsd_rte;
	wire [17: 0] vsd_raddr;
	wire [ 8: 0] vsd_rcount;
	wire [31: 0] vsd_rd;
	wire [31: 0] vsd_q;
	wire [511:0] vsd_ldirty,vsd_rdirty;		//VRAM rows held only in the row caches (copied or filled by the CPU)
	wire         vsd_lwbq,vsd_rwbq;			//a main-bus read waits for such a row to be written to the SDRAM
	wire [ 8: 0] vsd_lwbq_row,vsd_rwbq_row;
	wire         vsd_lwbp,vsd_rwbp;				//a dirty row is being written to the SDRAM: writes into it go there too
	wire [ 8: 0] vsd_lwbrow,vsd_rwbrow;
	wire         vsd_lcr,vsd_rcr,vsd_lcr_v,vsd_rcr_v;	//a main-bus read of a dirty row, taken from the row cache
	wire [17: 0] vsd_lcr_a,vsd_rcr_a;
	wire [15: 0] vsd_lcr_q,vsd_rcr_q;


	bit          VRAM_LRDY,VRAM_RRDY;
	
	P3DO_VRAM vram_l
	(
		.CLK_MEM(clk_mem),
		.RST_N(~reset),
		
		.A(LA[19:2]),
		.D(RAM_DO[31:16]),
		.RAS_N(LRAS0_N),
		.CAS_N(LCAS_N),
		.WE_N(LWE_N),
		.OE_N(LOE_N),
		.DSF1(LDSF),
		.CPU_SP(SPORT_CPU),
		.RDY(VRAM_LRDY),
		.SP_BUSY(VRAM_LSPB),
		
		.SC(LSC),
		.SE_N(0),
		.SQ(VRAM_SQ[31:16]),
		.QSF(LQSF),
		.SRDY(VRAM_LSRDY),
		.DISP_DMA(P3DO_DISP_DMA),
		.CON_WAIT(vsd_con_wait),
		.DISP_BUS(P3DO_DISP_BUS),
		.LINE_ON(P3DO_VID_LINE),	//fix_late
		.LINE_PH(P3DO_VID_PFL),	//fix_late: this half shifts on the even video counts
		.SC_O(RSC),	//fix_late
		.DBG_STALE(lc_stale_l),	//Debug > Line check
		.DBG_RB(lc_rb_l),
		.DBG_CP(lc_cp_l),
		.REF_BUS(P3DO_REF_BUS),
		
		.EREQ(vsd_lreq),
		.EWE(vsd_lwe),
		.EADDR(vsd_laddr),
		.ECOUNT(vsd_lcount),
		.EACK(vsd_lack),
		.ETE(vsd_lte),
		.EQ(vsd_q),
		.ED(vsd_ld),

		.DIRTY(vsd_ldirty),
		.WBQ(vsd_lwbq),
		.WBQ_ROW(vsd_lwbq_row),
		.WBP(vsd_lwbp),
		.WBR(vsd_lwbrow),
		.CR(vsd_lcr),
		.CR_A(vsd_lcr_a),
		.CR_V(vsd_lcr_v),
		.CR_Q(vsd_lcr_q)
	);
	
	P3DO_VRAM vram_r
	(
		.CLK_MEM(clk_mem),
		.RST_N(~reset),
		
		.A(RA[19:2]),
		.D(RAM_DO[15:0]),
		.RAS_N(RRAS0_N),
		.CAS_N(RCAS_N),
		.WE_N(RWE_N),
		.OE_N(ROE_N),
		.DSF1(RDSF),
		.CPU_SP(SPORT_CPU),
		.RDY(VRAM_RRDY),
		.SP_BUSY(VRAM_RSPB),
		
		.SC(RSC),
		.SE_N(0),
		.SQ(VRAM_SQ[15:0]),
		.QSF(RQSF),
		.SRDY(VRAM_RSRDY),
		.DISP_DMA(P3DO_DISP_DMA),
		.CON_WAIT(vsd_con_wait),
		.DISP_BUS(P3DO_DISP_BUS),
		.LINE_ON(P3DO_VID_LINE),	//fix_late
		.LINE_PH(~P3DO_VID_PFL),	//fix_late: this half shifts on the even video counts
		.SC_O(LSC),	//fix_late
		.DBG_STALE(lc_stale_r),	//Debug > Line check
		.DBG_RB(lc_rb_r),
		.DBG_CP(lc_cp_r),
		.REF_BUS(P3DO_REF_BUS),
		
		.EREQ(vsd_rreq),
		.EWE(vsd_rwe),
		.EADDR(vsd_raddr),
		.ECOUNT(vsd_rcount),
		.EACK(vsd_rack),
		.ETE(vsd_rte),
		.EQ(vsd_q),
		.ED(vsd_rd),

		.DIRTY(vsd_rdirty),
		.WBQ(vsd_rwbq),
		.WBQ_ROW(vsd_rwbq_row),
		.WBP(vsd_rwbp),
		.WBR(vsd_rwbrow),
		.CR(vsd_rcr),
		.CR_A(vsd_rcr_a),
		.CR_V(vsd_rcr_v),
		.CR_Q(vsd_rcr_q)
	);
	
	assign RAM_DI = sdr_dout;
	assign PDI = !SRAMR_N ? (ddr_io_do>>{~PA[3:2],3'b000}) & 32'h000000FF : ddr_io_do;

	
	//DDRAM
	wire [31: 0] ddr_io_do;
	wire         ddr_io_busy;
	reg          ioctl_wr_delayed;
	always @(posedge clk_sys) begin
		ioctl_wr_delayed <= ioctl_wr;
	end
	
	wire [15: 0] ddr_nvram_do;
	wire         ddr_nvram_busy;
	
	wire         ddr_busy;
	
	ddram ddram
	(
		.*,
		.clk(clk_mem),
		.rst(mem_rst),
	
		//
		.io_addr(bios_download || kanji_download ? {1'b0,kanji_download,ioctl_addr[19:2]} : !SRAMW_N || !SRAMR_N ? {1'b1,6'b000000,PA[16:4]} : {1'b0,ROM_SEL,PA[19:2]}),
		.io_din (bios_download || kanji_download ? {2{ioctl_data[7:0],ioctl_data[15:8]}} : {4{PDO}}),
		.io_we  (bios_download || kanji_download ? {~ioctl_addr[1],~ioctl_addr[1],ioctl_addr[1],ioctl_addr[1]}&{4{ioctl_wr|ioctl_wr_delayed}} : !SRAMW_N ? (4'h8>>PA[3:2])&{4{MCLK_CE}} : 4'b0000),
		.io_rd  (bios_download || kanji_download ? 1'b0 : (~ROMCS_N|~SRAMR_N)&MCLK_CE),
		.io_dout(ddr_io_do),
		.io_busy(ddr_io_busy),
		
		.nvram_addr({sd_lba[5:0],tmpram_addr}),
		.nvram_din ({tmpram_dout[7:0],tmpram_dout[15:8]}),
		.nvram_wr  (tmpram_req & bk_loading),
		.nvram_rd  (tmpram_req & ~bk_loading),
		.nvram_dout(ddr_nvram_do),
		.nvram_busy(ddr_nvram_busy),
		
		.sclk(1'b0),
		.laddr('0),
		.ldin ('0),
		.lras (1'b0),
		.lwe  ('0),
		.lrd  (1'b0),
		.ldout(),
		.raddr('0),
		.rdin ('0),
		.rras (1'b0),
		.rwe  ('0),
		.rrd  (1'b0),
		.rdout(),
		.busy(ddr_busy),
		
		.bladdr('0),
		.blwr  (1'b0),
		.blrd  (1'b0),
		.braddr('0),
		.brwr  (1'b0),
		.brrd  (1'b0),
		.bfw   (1'b0),
		.ba(),
		.bin('0),
		.bout(),
		.blte(),
		.brte(),
		.bbusy()
	);

	reg pause_mem;
	always @(posedge clk_sys) begin
		bit cond;
		
		if (reset) begin
			pause_mem <= 0;
		end else if (CE_F) begin
			cond = ddr_io_busy || ddr_busy || !VRAM_LRDY || !VRAM_RRDY || DBG_PAUSE || sdr_mem_wait;
			if (cond && !pause_mem) begin
				pause_mem <= 1;
			end
			if (!cond && pause_mem) begin
				pause_mem <= 0;
			end
		end
	end
	wire pause = pause_mem | vsd_pause;
	assign vsd_con_wait = pause_mem;	//fix_disp
	
	/////////////////////////  STATE SAVE/LOAD  /////////////////////////////
	wire downloading = save_download;
	wire bk_change  = ~SRAMW_N;
	wire bk_load    = status[12];
	wire bk_save    = status[13];
	wire autosave   = status[14];

	reg bk_ena = 0;
	reg sav_pending = 0;
	always @(posedge clk_sys) begin
		reg old_downloading = 0;
		reg old_change = 0;

		old_downloading <= downloading;
		if(downloading && !old_downloading) bk_ena <= 0;

		//Save file always mounted in the end of downloading state.
		if(downloading && img_mounted && !img_readonly) bk_ena <= 1;

		old_change <= bk_change;
		if (bk_change && !old_change) sav_pending <= 1;
		else if (bk_state) sav_pending <= 0;
	end

	wire bk_save_a  = autosave & OSD_STATUS;
	reg  bk_loading = 0;
	reg  bk_state   = 0;
	always @(posedge clk_sys) begin
		reg old_downloading = 0;
		reg old_load = 0, old_save = 0, old_save_a = 0, old_ack;
		reg [1:0] state;

		old_downloading <= downloading;

		old_load   <= bk_load;
		old_save   <= bk_save;
		old_save_a <= bk_save_a;
		old_ack    <= sd_ack;

		if(sd_ack && !old_ack) {sd_rd, sd_wr} <= 0;

		if (!bk_state) begin
			tmpram_tx_start <= 0;
			state <= 0;
			sd_lba <= 0;
			bk_loading <= 0;
			if (bk_ena && ((bk_load && !old_load) | (bk_save && !old_save) | (bk_save_a && !old_save_a && sav_pending))) begin
				bk_state <= 1;
				bk_loading <= bk_load;
				sd_rd <=  bk_load;
				sd_wr <= 0;
			end
			if (old_downloading && !bios_download && !kanji_download && bk_ena) begin
				bk_state <= 1;
				bk_loading <= 1;
				sd_rd <= 1;
				sd_wr <= 0;
			end
		end
		else begin
			if (bk_loading) begin
				case(state)
					0: begin
							sd_rd <= 1;
							state <= 1;
						end
					1: if (!sd_ack && old_ack) begin
							tmpram_tx_start <= 1;
							state <= 2;
						end
					2: if(tmpram_tx_finish) begin
							tmpram_tx_start <= 0;
							state <= 0;
							sd_lba <= sd_lba + 1'd1;
							if (sd_lba == 32'h3F) bk_state <= 0;
						end
				endcase
			end
			else begin
				case(state)
					0: begin
							tmpram_tx_start <= 1;
							state <= 1;
						end
					1: if (tmpram_tx_finish) begin
							tmpram_tx_start <= 0;
							sd_wr <= 1;
							state <= 2;
						end
					2: if (!sd_ack && old_ack) begin
							state <= 0;
							sd_lba <= sd_lba + 1'd1;
							if (sd_lba == 32'h3F) bk_state <= 0;
						end
				endcase
			end
		end
	end

	wire [15:0] tmpram_dout;
	wire [15:0] tmpram_din = {ddr_nvram_do[7:0],ddr_nvram_do[15:8]};
	wire        tmpram_busy = ddr_nvram_busy;

	wire [15:0] tmpram_sd_buff_q;
	dpram_dif #(8,16,8,16) tmpram
	(
		.clock(clk_sys),

		.address_a(tmpram_addr),
		.wren_a(~bk_loading & tmpram_req & ~tmpram_busy),
		.data_a(tmpram_din),
		.q_a(tmpram_dout),

		.address_b(sd_buff_addr),
		.wren_b(sd_buff_wr & sd_ack),
		.data_b(sd_buff_dout),
		.q_b(tmpram_sd_buff_q)
	);

	reg  [8:1] tmpram_addr;
	reg tmpram_tx_start;
	reg tmpram_tx_finish;
	reg tmpram_req;
	always @(posedge clk_sys) begin
		reg state;
		
		if (tmpram_req && !tmpram_busy) tmpram_req <= 0;

		if (~tmpram_tx_start) {tmpram_addr, state, tmpram_tx_finish} <= '0;
		else if (~tmpram_tx_finish) begin
			if (!state) begin
				tmpram_req <= 1;
				state <= 1;
			end
			else if (tmpram_req && !tmpram_busy) begin
				state <= 0;
				if (~&tmpram_addr) tmpram_addr <= tmpram_addr + 1'd1;
				else tmpram_tx_finish <= 1;
			end
		end
	end

	assign sd_buff_din = tmpram_sd_buff_q; 
	

	////////////////////////////////////////////////////////////////
	wire [ 2: 0] scale = '0;//status[3:1];
	reg          forced_scandoubler_sync;
	reg  [ 2: 0] scale_sync;
	
	reg          INTERLACE,FIELD;
	always @(posedge clk_vid) begin
		forced_scandoubler_sync <= 0;//forced_scandoubler;
		scale_sync <= scale;
		INTERLACE <= status[19];
		FIELD <= P3DO_FIELD;
	end
	wire [ 2: 0] sl = scale_sync;
	
	assign CLK_VIDEO = clk_vid;
	assign VGA_SL = {~INTERLACE,~INTERLACE} & sl[1:0];
	assign VGA_F1 = INTERLACE & FIELD;
	
	//Debug: share of each frame where the console waits for the DDR3, drawn over the picture
	wire [23:0] meter_rgb, pmeter_rgb;
	//(the VRAM wait registered: the meter counts frames, a clock later changes nothing, and the wait comes from clk_mem)
	reg         meter_vram_wait;
	always @(posedge clk_sys) meter_vram_wait <= ~VRAM_LRDY | ~VRAM_RRDY | vsd_pause | sdr_mem_wait;
	P3DO_PAUSE_METER pause_meter
	(
		.CLK(clk_sys),
		.PAUSE(pause),
		.DDR_BUSY(ddr_busy),
		.VRAM_WAIT(meter_vram_wait),	//VRAM in SDRAM: serial-port blocks, frame-buffer reads, accesses to another row
		.IO_BUSY(ddr_io_busy),
		.ENABLE(status[22]),

		.VCLK(clk_vid),
		.CE_PIX(DCLK),
		.HBL_N(HBL_N),
		.VBL_N(VBL_N),
		.RGB_IN({R,G,B}),
		.RGB_OUT(pmeter_rgb)
	);

	//Debug: displayed and drawn screens (FPGA memory or DDR3), cel engine load, new pictures per second
	P3DO_DEBUG_INFO debug_info
	(
		.CLK(clk_sys),
		.PAL(PAL),
		.SPRON(dbg_spron),
		.WBASE(dbg_wbase),
		.VCURR(dbg_vcurr),
		.VCURR_STB(dbg_vcurr_stb),
		.BRAM4_OFFS(BRAM4_OFFS),
		.BRAM2_OFFS(BRAM2_OFFS),
		.BRAM1_OFFS(BRAM1_OFFS),
		.BRAM_BLOCKS(`USE_BRAM_BLOCKS_FOR_VRAM != 0),
		.VRAM_SDRAM(1'b1),	//this core keeps the whole VRAM in SDRAM
		.ENABLE(status[53]),

		.VCLK(clk_vid),
		.CE_PIX(DCLK),
		.HBL_N(HBL_N),
		.VBL_N(VBL_N),
		.RGB_IN(pmeter_rgb),
		.RGB_OUT(meter_rgb)
	);

	//Debug > Line check: lines where a video word was shifted before the serial register held it (either VRAM half),
	//counted at the end of each line's shifting (free-running; the overlay counts from the moment it is turned on)
	reg  [15:0] lc_stale_lines;
	reg         lc_stale_line, lc_line_old;
	always @(posedge clk_mem) begin
		lc_line_old <= P3DO_VID_LINE;
		if (lc_line_old && !P3DO_VID_LINE) begin
			if (lc_stale_line && ~&lc_stale_lines) lc_stale_lines <= lc_stale_lines + 16'd1;
			lc_stale_line <= lc_stale_l | lc_stale_r;
		end
		else if (lc_stale_l | lc_stale_r) lc_stale_line <= 1'b1;
	end

	//Debug > Line check v5: what the console waits for, registered in clk_sys (the cache's ready flags come from clk_mem):
	//01 DDR3 read of the BIOS or kanji ROM, 02 DDR3 access to the save memory, 04 video memory cache not ready, 08 main
	//memory (SDRAM), 10 freeze while the SDRAM serves the serial port, 20 debug pause (keyboard Pause key), 40 the save
	//file moving between the SD card and the DDR3 meanwhile, 80 DDR3 port of the old video memory (tied off here: never expected)
	reg         lc_io_sram;	//the last DDR3 io access was to the save memory (else to a ROM)
	reg  [ 7:0] lc_src;
	always @(posedge clk_sys) begin
		if (!ROMCS_N) lc_io_sram <= 1'b0;
		else if (!SRAMR_N || !SRAMW_N) lc_io_sram <= 1'b1;
	end
	always @(posedge clk_sys) lc_src <= {ddr_busy, ddr_nvram_busy, DBG_PAUSE, vsd_pause, sdr_mem_wait, ~VRAM_LRDY | ~VRAM_RRDY, ddr_io_busy & lc_io_sram, ddr_io_busy & ~lc_io_sram};

	//Debug > Line check v6: SDRAM blocks of the video memory cache (both halves), free-running counts by kind (clk_mem):
	//writes of dirty rows, fills of the video's serial register, fills of the CPU's copy register; and the CPU's serial-port
	//work under way (flash write, masked write transfer)
	reg  [ 7:0] lc_bw = 8'd0, lc_bs = 8'd0, lc_bb = 8'd0;
	reg         lc_ack_l_old = 1'b0, lc_ack_r_old = 1'b0;
	reg  [ 1:0] lc_cp = 2'd0;
	wire        lc_ack_l = vsd_lack & ~lc_ack_l_old;
	wire        lc_ack_r = vsd_rack & ~lc_ack_r_old;
	always @(posedge clk_mem) begin
		lc_ack_l_old <= vsd_lack;
		lc_ack_r_old <= vsd_rack;
		lc_bw <= lc_bw + {7'd0, lc_ack_l & vsd_lwe} + {7'd0, lc_ack_r & vsd_rwe};
		lc_bs <= lc_bs + {7'd0, lc_ack_l & ~vsd_lwe & ~lc_rb_l} + {7'd0, lc_ack_r & ~vsd_rwe & ~lc_rb_r};
		lc_bb <= lc_bb + {7'd0, lc_ack_l & ~vsd_lwe & lc_rb_l} + {7'd0, lc_ack_r & ~vsd_rwe & lc_rb_r};
		lc_cp <= lc_cp_l | lc_cp_r;
	end

	//Debug > Line check: late line starts, longest line start, lines with words not loaded in time, longest pause
	wire [23:0] lc_rgb;
	P3DO_LINE_CHECK line_check
	(
		.CLK(clk_sys),
		.PAUSE(pause),
		.SRC(lc_src),
		.LS_RUN(dbg_ls_run),
		.LS_T(dbg_ls_t),
		.LS_STB(dbg_ls_stb),
		.LS_LATE(dbg_ls_late),
		.STALE_LINES(lc_stale_lines),
		.BLK_W(lc_bw),
		.BLK_S(lc_bs),
		.BLK_B(lc_bb),
		.CPY(lc_cp),
		.VCNT(dbg_vcnt),
		.ENABLE(status[55]),

		.VCLK(clk_vid),
		.CE_PIX(DCLK),
		.HBL_N(HBL_N),
		.VBL_N(VBL_N),
		.RGB_IN(meter_rgb),
		.RGB_OUT(lc_rgb)
	);

	//Light guns: crosshairs over the picture (gun 1 red, gun 2 green), picture sensors
	wire [23:0] gun_rgb;
	P3DO_GUN_VIDEO gun_video
	(
		.CLK(clk_sys),
		.NUM(gun_num),
		.SIZE(status[45:44]),
		.AIM0_X(gun0_x),
		.AIM0_Y(gun0_y),
		.AIM0_ON(gun0_on),
		.AIM1_X(gun1_x),
		.AIM1_Y(gun1_y),
		.AIM1_ON(gun1_on),
		.LIT0(gunv_lit0),
		.LIT0_X(gunv_lit0_x),
		.LIT0_Y(gunv_lit0_y),
		.LIT0_N(gunv_lit0_n),
		.LIT1(gunv_lit1),
		.LIT1_X(gunv_lit1_x),
		.LIT1_Y(gunv_lit1_y),
		.LIT1_N(gunv_lit1_n),

		.VCLK(clk_vid),
		.CE_PIX(DCLK),
		.HBL_N(HBL_N),
		.VBL_N(VBL_N),
		.RGB_IN(lc_rgb),
		.RGB_OUT(gun_rgb)
	);

	//Input > Show controllers: what each MiSTer player, the mouse and the SNAC GunCons do in the 3DO (menu_b)
	wire [23:0] ctrl_rgb;
	P3DO_CTRL_INFO ctrl_info
	(
		.CLK(clk_sys),
		.ENABLE(status[54]),
		.PADS(pad_sel),
		.GUN_MODE(gun_mode),
		.STICK(status[35] & ~stick_mask),
		.MOUSE3DO(status[36] & ~mouse_mask),
		.ARCADE(arcade_on),
		.JOY0(joystick_0[12:0]),
		.JOY1(joystick_1[12:0]),
		.JOY2(joystick_2[12:0]),
		.JOY3(joystick_3[12:0]),
		.JOY4(joystick_4[12:0]),
		.JOY5(joystick_5[12:0]),
		.PS2_MOUSE(ps2_mouse),
		.SNAC_BTN(gun_sat ? {4'd0, sat_start, sat_trig} : {gc1_btn, gc0_btn}),
		.VBL_N(VBL_N),

		.VCLK(clk_vid),
		.CE_PIX(DCLK),
		.HBL_N(HBL_N),
		.RGB_IN(gun_rgb),
		.RGB_OUT(ctrl_rgb)
	);

	wire vga_de;
	video_mixer #(.LINE_LENGTH(8), .HALF_DEPTH(0), .GAMMA(1)) video_mixer
	(
		.*,
	
		.ce_pix(DCLK),	
		.scandoubler(~INTERLACE && (scale_sync || forced_scandoubler_sync)),
		.hq2x(0),	
		.freeze_sync(),
	
		.VGA_DE(vga_de),

		.R(ctrl_rgb[23:16]),
		.G(ctrl_rgb[15: 8]),
		.B(ctrl_rgb[ 7: 0]),
	
		// Positive pulses.
		.HSync(~HS_N),
		.VSync(~VS_N),
		.HBlank(~HBL_N),
		.VBlank(~VBL_N)
	);
	
	reg [ 1: 0] vcrop_mode;
	reg [ 3: 0] vcopt;
	reg [ 1: 0] vf_scale;
	reg         en216p;
	reg [ 4: 0] voff;
	reg [ 9: 0] crop_size;
	always @(posedge CLK_VIDEO) begin
		vcrop_mode <= status[9:8];
		vcopt <= '0;
		vf_scale <= status[7:6];
		en216p <= ((HDMI_WIDTH == 1920) && (HDMI_HEIGHT == 1080) && !forced_scandoubler_sync && !scale_sync);
		voff <= (vcopt < 6) ? {vcopt,1'b0} : ({vcopt,1'b0} - 5'd24);
		case (vcrop_mode)
			  2'b01: crop_size <= 10'd216;  // 216p
			  2'b10: crop_size <= 10'd224;  // 224p
			  default: crop_size <= 10'd0;  // Disabled
		 endcase
	end
	
	video_freak video_freak
	(
		.*,
		.VGA_DE_IN(vga_de),
		.ARX(12'd4),
		.ARY(12'd3),
		.CROP_SIZE((en216p && vcrop_mode == 2'd1) || vcrop_mode >= 2'd2 ? crop_size : 10'd0),
		.CROP_OFF(voff),
		.SCALE(vf_scale)
	);


	//debug
	reg  [7:0] SCRN_EN = 8'b11111111;
	reg  [2:0] SND_EN = 3'b111;
	reg        DBG_PAUSE = 0;
//	reg        DBG_BREAK = 0;
//	reg        DBG_RUN = 0;
	
	reg  [7:0] DBG_EXT = '1;
	
	wire       pressed = ps2_key[9];
	wire [8:0] code    = ps2_key[8:0];
	always @(posedge clk_sys) begin
		reg old_state = 0;
	
//		DBG_RUN <= 0;
		DBG_EXT[7:4] <= '0;
		
		old_state <= ps2_key[10];
		if((ps2_key[10] != old_state) && pressed) begin
			casex(code)
				'h005: begin SCRN_EN[0] <= ~SCRN_EN[0]; end 	// F1
				'h006: begin SCRN_EN[1] <= ~SCRN_EN[1]; end 	// F2
				'h004: begin SCRN_EN[2] <= ~SCRN_EN[2]; end 	// F3
				'h00C: begin SCRN_EN[3] <= ~SCRN_EN[3]; end 	// F4
				'h003: begin SCRN_EN[4] <= ~SCRN_EN[4]; end 	// F5
				'h00B: begin SCRN_EN[5] <= ~SCRN_EN[5]; end 	// F6
				'h083: begin SCRN_EN[6] <= ~SCRN_EN[6]; end 	// F7
				'h00A: begin SND_EN[0] <= ~SND_EN[0]; end 	// F8
				'h001: begin SND_EN[1] <= ~SND_EN[1]; end 	// F9
				'h009: begin SND_EN[2] <= ~SND_EN[2]; end 	// F10
				'h078: begin SCRN_EN <= '1; SND_EN <= '1; DBG_EXT <= '1; end 	// F11
`ifdef DEBUG
//				'h009: begin DBG_BREAK <= ~DBG_BREAK; end 	// F10
//				'h078: begin DBG_RUN <= 1; end 	// F11
				'h177: begin DBG_PAUSE <= ~DBG_PAUSE; end 	// Pause
				'h016: begin DBG_EXT[0] <= ~DBG_EXT[0]; end 	// 1
				'h01E: begin DBG_EXT[1] <= ~DBG_EXT[1]; end 	// 2
				'h026: begin DBG_EXT[2] <= ~DBG_EXT[2]; end 	// 3
				'h025: begin DBG_EXT[3] <= ~DBG_EXT[3]; end 	// 4
`endif
			endcase
		end
		
		if(pressed) begin
			casex(code)
`ifdef DEBUG
				'h02E: begin DBG_EXT[4] <= 1; end 	// 5
				'h036: begin DBG_EXT[5] <= 1; end 	// 6
				'h03D: begin DBG_EXT[6] <= 1; end 	// 7
				'h03E: begin DBG_EXT[7] <= 1; end 	// 8
`endif
				'h07B: begin DBG_EXT[6] <= 1; end 	// Num-
				'h079: begin DBG_EXT[7] <= 1; end 	// Num+
				default:;
			endcase
		end
	end

endmodule
