module MADAM
(
	input              CLK,
	input              RST_N,
	input              EN,
	
	input              CE_R,
	input              CE_F,
	input              CE_RP,		//a CE_R while the console is stopped for the memory (VRAM in SDRAM)

//	input              RESET_N,
	
	input      [31: 0] A,
	input      [31: 0] DI,
	output     [31: 0] DO,
	
	input      [31: 0] CPU_DI,
	output     [31: 0] CPU_DO,
	input              nRW,
	input              nWB,
	input              nMREQ,
	input              SEQ,
	input              nOPC,
	input              nTRANS,
	input              LOCK,
	output             DBE,
	output             nCPURES,
	output             MCLK_PH1,
	output             MCLK_PH2,
	output             PH1,
	
	input              VCE,
	output reg         LPSC_N,
	output reg         RPSC_N,
	input              SRDY,
	
	output     [23: 2] LA,
	output             LRAS0_N,
	output             LRAS2_N,
	output             LRAS3_N,
	output             LCAS_N,
	output     [ 1: 0] LWE_N,
	output             LOE_N,
	output reg         LSC,
	output             LDSF,
	input              LQSF,
	output     [ 3: 0] LCODE,
	output             CFB_RD,
	output             SPORT_CPU,		//the VRAM cycle is a serial-port access of the CPU (copy, flash write), not of the video
	input              VRAM_SP_BUSY,	//the VRAM is still busy with a copy or a flash write of the CPU (VRAM in SDRAM)
	output     [23: 2] RA,
	output             RRAS0_N,
	output             RRAS2_N,
	output             RRAS3_N,
	output             RCAS_N,
	output     [ 1: 0] RWE_N,
	output             ROE_N,
	output reg         RSC,
	output             RDSF,
	input              RQSF,
	output     [ 3: 0] RCODE,
	
	input              DMAREQ,
	input      [ 4: 0] DMACH,
	output     [ 2: 0] CLC,
	input              CREADY_N,
	input              PCSC,
	input              MIRQ_N,
	output             PB_INT,//
	
	input              PBDIN,
	output             PBDOUT,
	output             PBCLK,
	
	input      [31: 0] PDI,
	output     [ 7: 0] PDO,
	output             ROMCS_N,
	output             SRAMW_N,
	output             SRAMR_N,
	
	output             CLIO_OE,
	
	output             SYSRAM_EN,
	
	output             FIELD,
	output             DISP_DMA,		//fix_disp: a display DMA (display list, video transfers) is asked for or running
	output             DISP_BUS,		//fix_disp2: the bus is in a display DMA state (MADAM alone uses it, and reads)
	output reg         VID_LINE,		//fix_late: the video words of a line are being shifted (a clock after MADAM_SPORT, as LSC / RSC)
	output reg         VID_PFL,		//fix_late: VIDOUT_PFL as LSC / RSC see it (1: LSC on the even video counts)
	output             REF_BUS,		//fix_ref: the bus is in a memory refresh cycle
	
	input              DBG_SPR_EN,
	input      [ 7: 0] DBG_EXT,
	output             DBG_SPRON,		//debug overlay (debug_info.sv): the cel engine runs
	output     [23: 0] DBG_WBASE,		//  its frame buffer (REGCTL3)
	output     [23: 0] DBG_VCURR,		//  current-line address of a display list entry that loads one
	output             DBG_VCURR_STB,
	output     [10: 0] DBG_LS_T,		//line check (MADAM_SPORT)
	output             DBG_LS_STB,
	output             DBG_LS_LATE,
	output             DBG_LS_RUN,		//line check v5 (MADAM_SPORT)
	output      [ 9:0] DBG_VCNT		//line check v6 (MADAM_SPORT)
	
`ifdef DEBUG
	                  ,
	output     [23: 0] DBG_LA,
	output     [23: 0] DBG_RA,
	output reg         FAILED_AREA,
	output reg         DBG_HOOK
`endif
);

	import P3DO_PKG::*; 

	parameter bit [31: 0] REV = 32'h01020000;
	
	bit  [31: 0] MSYS;
	bit  [31: 0] MCTL;
	
	//Math
	bit  [ 3: 0] MATH_CTRL;
	bit  [ 5: 0] MATH_MODE;
	bit  [63: 0] MATH_DIV_N;
	bit  [31: 0] MATH_DIV_Z;
	bit  [63: 0] MATH_DIV_RES;
	bit          MATH_ON;
	bit  [ 1: 0] MATH_MCOL,MATH_MROW;
	bit  [63: 0] MATH_ACC;
	bit  [ 1: 0] MATH_RES_ROW;
	bit          MATH_RES_DONE;
	bit          MATH_BANK,MATH_WORK_BANK;
	
	bit          PHASE1,PHASE2;
	BusState_t   BUS_STATE;
	bit          BUS_PB;
	AddrGenCtl_t DMA_CTL;
	AddrGenCtl_t DMA_CTL2_NX;		//(the arbiter's DMA control and CPU grant of the next clock, for the DMA stack read a clock ahead)
	bit          CPU_GRANT_NX;
	//as they will be after a clock with CE_R (_D) or after this clock (_NX), for the memory signals of MADAM_AG
	bit          PHASE1_D,PHASE2_D;
	bit          CPU_GRANT_D,EXTP_GRANT_D,SE_GRANT_D,PLAYER_GRANT_D;
	bit          DMA_ADDR_SEL_D;
	bit          CPU_ACCESS_NX,CPU_START_NX,CPU_MERGE_NX;
	bit  [ 3: 0] CPU_WE_NX;
	bit  [23: 1] SE_ADDR_A_D,SE_ADDR_B_D;
	bit          SE_WRITE_A_D,SE_WRITE_B_D,SE_DRAW_B_D;
	
	//CPU
	bit          CPU_GRANT;
	bit          CPU_READY;
	bit          CPU_ACCESS;
	bit          CPU_START;
	bit  [ 3: 0] CPU_WE;
	AddrGenCtl_t CPU_AG_CTL;
	
	//EXTP
	bit          CLIO_REQ;
	bit          EXTP_REQ;
	bit          EXTP_ACK;
	bit          EXTP_GRANT;
	AddrGenCtl_t EXTP_AG_CTL;
	bit  [ 2: 0] EXTP_NEXT;
	bit  [10: 0] H_CNT;
	bit  [ 9: 0] V_CNT;
	
	//AG
	bit  [23: 2] MADR;
	bit  [31: 0] AG_MDTO;
	bit          MWR;
	bit          LMIDLINE_REQ;
	bit          RMIDLINE_REQ;
	bit          AG_PBI;
	bit          AG_REG_OVF;
	bit          AG_REG_ZERO;

	//SE
	bit  [31: 0] SE_MDTO;
	bit  [ 2: 0] SCOBLD_REQ;
	bit  [ 2: 0] SCOB_SEL;
	bit  [ 1: 0] SPRDATA_REQ;
	bit  [ 1: 0] SPR_SEL;
	bit          SPRDRAW_REQ;
	bit  [ 2: 0] CFB_SEL;
	bit          CFB_SUSPEND;
	bit          SPRPAUS_REQ;
	bit          SPREND_REQ;
	bit          SE_ACK;
	bit  [ 3: 0] SE_STAT;
	assign DBG_SPRON = SE_STAT[0];
	AddrGenCtl_t SE_AG_CTL;
	bit          SE_GRANT;
	bit  [23: 1] SE_ADDR_A,SE_ADDR_B;
	bit          SE_WRITE_A,SE_WRITE_B;
	bit          SE_RAS_A,SE_RAS_B;
	bit          SE_READ;

	//S-PORT
	bit          CLUTWR_REQ;
	bit          CLUTWR_ACK;
	bit          CLUTWR_FORCE;
	bit          VIDOUT_REQ;
	bit          VIDOUT_PFL;
	bit          VIDMID_REQ;
	bit          VIDMID_CURR,VIDMID_FIRST;
	bit          VIDOUT_ACK;
	bit          SPORT_DISP_PEND;	//fix_pend: MADAM_SPORT DISP_PEND
	assign DISP_DMA = SPORT_DISP_PEND | CLUTWR_REQ | VIDOUT_REQ | VIDMID_REQ | (BUS_STATE >= CLUT_PREINIT1 && BUS_STATE <= VID_MIDCURR1);	//fix_disp
	assign DISP_BUS = (BUS_STATE >= CLUT_PREINIT1 && BUS_STATE <= VID_MIDCURR1);	//fix_disp2
	bit          DISP_SOON;	//fix_vdl: an entry of the display list is asked for soon (MADAM_SPORT)
	assign REF_BUS = (BUS_STATE == REF_PREINIT1 || BUS_STATE == REF_INIT0 || BUS_STATE == REF_INIT1 || BUS_STATE == REF_WRITE0 ||
	                  BUS_STATE == REF_WRITE1 || BUS_STATE == REF_WRITE2 || BUS_STATE == REF_WRITE3);	//fix_ref
	AddrGenCtl_t SPORT_AG_CTL;
	bit          SPORT_GRANT;
	bit          SPORT_LINE0;
	bit          SPORT_LSC,SPORT_RSC;
	bit          SPORT_VID_LINE;	//fix_late

	//PLAYER BUS
	bit  [31: 0] PLAYER_MDTO;
	AddrGenCtl_t PLAYER_AG_CTL;
	bit          PLAYER_GRANT;
	bit          PLAYER_REQ;
	bit          PLAYER_INT;
	bit          REFRESH_REQ;
	
	//SLOW BUS
	bit          BOOT_ROM;
	
	typedef enum bit [2:0] {
		MATH_IDLE,
		MATH_MUL_MATRIX,
		MATH_MATRIX_WAIT0,
		MATH_MATRIX_WAIT1,
		MATH_DIV,
		MATH_MUL,
		MATH_MUL_WAIT
	} MathState_t;
	MathState_t MATH_ST;
	
	wire CPU_REG_SEL = (A[31:16] == 16'h0330 && CPU_GRANT);
	wire REG_CTRL_SEL = CPU_REG_SEL && A[15:0] >= 16'h0000 && A[15:0] <= 16'h00FF;
	wire REG_SE_SEL = CPU_REG_SEL && A[15:0] >= 16'h0100 && A[15:0] <= 16'h01FF;
	wire REG_DMA_SEL = CPU_REG_SEL && A[15:0] >= 16'h0400 && A[15:0] <= 16'h05FF;
	wire REG_MATRIX_SEL = CPU_REG_SEL && A[15:0] >= 16'h0600 && A[15:0] <= 16'h06FF;
	wire REG_MATH_SEL = CPU_REG_SEL && A[15:0] >= 16'h07F0 && A[15:0] <= 16'h07FF;
	always @(posedge CLK or negedge RST_N) begin
		bit          MATH_START;
		bit  [31: 0] MATH_M,MATH_V;
		bit  [63: 0] MATH_RES;
		bit          MATH_STEP,MATH_CALC_ROW_START,MATH_CALC_ROW_END;
		bit  [ 1: 0] MATH_CALC_ROW;
		bit  [ 1: 0] MATRIX_LAST;
		bit  [ 5: 0] DIV_DELAY;
		
		if (!RST_N) begin
			MSYS <= 32'h00000029;
			MCTL <= 32'h00000000;
			BOOT_ROM <= 1;
			
			MATH_ST <= MATH_IDLE;
			MATH_CTRL <= '0;
			MATH_MODE <= '0;
			MATH_ON <= 0;
			MATH_WORK_BANK <= 0;
		end
		else if (CE_R) begin
			if ((A[31:20] == 12'h030 || A[31:20] == 12'h031) && !nRW) begin//???
				if (BOOT_ROM) BOOT_ROM <= 0;
			end
				
			if (REG_CTRL_SEL && nRW) begin
				case ({A[7:2],2'b00})
					8'h04: MSYS <= CPU_DI;
					8'h08: MCTL <= CPU_DI;
					default:;
				endcase
			end
			
			if (PLAYER_INT) begin
				MCTL[15] <= 0;
			end
			
			
			if (REG_MATH_SEL && nRW && MCLK_PH2) begin
				case ({A[3:2],2'b00})
					4'h0: MATH_CTRL <= MATH_CTRL | CPU_DI[3:0];
					4'h4: MATH_CTRL <= MATH_CTRL & ~CPU_DI[3:0];
					4'hC: begin
						MATH_MODE <= CPU_DI[5:0];
						MATH_START <= |CPU_DI[5:0];
//						MATH_CTRL[3] <= ~MATH_CTRL[3];
						MATH_WORK_BANK <= MATH_BANK;
						MATH_BANK <= ~MATH_BANK;
					end
					default:;
				endcase
			end
			if (REG_MATRIX_SEL && nRW && MCLK_PH2) begin
				case ({A[7:2],2'b00})
					8'h80: MATH_DIV_N[63:32] <= CPU_DI;
					8'h84: MATH_DIV_N[31: 0] <= CPU_DI;
					default:;
				endcase
			end
			MATRIX_LAST = (MATH_MODE[1] ? 2'd2 : 2'd3);
			
			{MATH_STEP,MATH_CALC_ROW_START,MATH_CALC_ROW_END} <= '0;
			case (MATH_ST)
				MATH_IDLE: begin
					MATH_ON <= 0;
					if (MATH_START) begin
						MATH_START <= 0;
						MATH_ON <= 1;
						MATH_ST <= MATH_MUL_MATRIX;
					end
				end
				
				MATH_MUL_MATRIX: begin
					MATH_M <= MATRIX_DO;
					MATH_V <= !MATH_WORK_BANK ? VECTOR0_DO : VECTOR1_DO;
					MATH_STEP <= 1;
					MATH_CALC_ROW_START <= (MATH_MCOL == 2'd0);
					MATH_CALC_ROW_END <= (MATH_MCOL == MATRIX_LAST);
					MATH_CALC_ROW <= MATH_MROW;
					MATH_MCOL <= MATH_MCOL + 2'd1;
					if (MATH_MCOL == MATRIX_LAST) begin
						MATH_MCOL <= '0;
						MATH_MROW <= MATH_MROW + 2'd1;
						if (MATH_MROW == MATRIX_LAST) begin
							MATH_MROW <= '0;
							MATH_ST <= MATH_MATRIX_WAIT0;
						end
					end
				end
				
				MATH_MATRIX_WAIT0: begin
					if (MATH_MODE == 6'h03) begin
						MATH_ST <= MATH_MATRIX_WAIT1;
					end else begin
						MATH_ST <= MATH_IDLE;
					end
				end
				
				MATH_MATRIX_WAIT1: begin
					MATH_DIV_Z <= MATH_ACC[47:16];
					DIV_DELAY <= 6'd5;
					MATH_ST <= MATH_DIV;
				end
				
				MATH_DIV: begin
					DIV_DELAY <= DIV_DELAY - 1'd1;
					if (DIV_DELAY <= 0) begin
						MATH_M <= MATH_DIV_RES[47:16] + ((MATH_DIV_Z != 32'd0 && MATH_DIV_RES[63] && MATH_DIV_RES[15:0] != 16'h0000) ? 32'd1 : 32'd0);	//16.16 quotient cut toward zero
						MATH_ST <= MATH_MUL;
					end
				end
				
				MATH_MUL: begin
					MATH_V <= !MATH_WORK_BANK ? MATH_OUT0_DO : MATH_OUT1_DO;
					MATH_STEP <= 1;
					MATH_CALC_ROW_START <= 1;
					MATH_CALC_ROW_END <= 1;
					MATH_CALC_ROW <= MATH_MROW;
					MATH_MROW <= MATH_MROW + 2'd1;
					if (MATH_MROW == 2'd1) begin
						MATH_MROW <= '0;
						MATH_ST <= MATH_MUL_WAIT;
					end
				end
				
				MATH_MUL_WAIT: begin
					MATH_ST <= MATH_IDLE;
				end
			endcase
			
			MATH_RES = ($signed(MATH_M) * $signed(MATH_V)) + (MATH_CALC_ROW_START ? '0 : $signed(MATH_ACC));
			{MATH_RES_DONE} <= '0;
			if (MATH_STEP) begin
				MATH_ACC <= MATH_RES;
				MATH_RES_ROW <= MATH_CALC_ROW;
				MATH_RES_DONE <= MATH_CALC_ROW_END;
			end
		end
	end
	
	madam_div div (/*.clock(CLK),*/ .numer(MATH_DIV_N), .denom(MATH_DIV_Z), .quotient(MATH_DIV_RES));
	
//	wire         MATH_VECTOR_BANK = 0;//MATH_CTRL[4];
	
	wire         MATRIX_WE = REG_MATRIX_SEL && A[7:0] <= 8'h3F && nRW && MCLK_PH2;
	wire [ 3: 0] MATRIX_RA = {MATH_MROW,MATH_MCOL};
	bit  [31: 0] MATRIX_DO;
	MADAM_MATH_MATRIX MATH_MATRIX (.CLK(CLK), .WA(A[5:2]), .DIN(CPU_DI), .WE(MATRIX_WE & CE_R), .RA(MATRIX_RA), .DOUT(MATRIX_DO));
	
	bit  [ 1: 0] VECTOR_N;
	
	wire         VECTOR_WE = REG_MATRIX_SEL && A[7:0] >= 8'h40 && A[7:0] <= 8'h4F && nRW && MCLK_PH2;
	wire [ 1: 0] VECTOR0_RA = !MATH_WORK_BANK && MATH_ON ? MATH_MCOL : A[3:2];
	bit  [31: 0] VECTOR0_DO;
	MADAM_MATH_VECTOR MATH_VECTOR0 (.CLK(CLK), .WA(A[3:2]), .DIN(CPU_DI), .WE(VECTOR_WE & ~MATH_BANK & CE_R), .RA(VECTOR0_RA), .DOUT(VECTOR0_DO));
	
	wire [ 1: 0] VECTOR1_RA =  MATH_WORK_BANK && MATH_ON ? MATH_MCOL : A[3:2];
	bit  [31: 0] VECTOR1_DO;
	MADAM_MATH_VECTOR MATH_VECTOR1 (.CLK(CLK), .WA(A[3:2]), .DIN(CPU_DI), .WE(VECTOR_WE &  MATH_BANK & CE_R), .RA(VECTOR1_RA), .DOUT(VECTOR1_DO));
	
	wire [ 1: 0] MATH_OUT_WA = MATH_RES_ROW;
	wire [31: 0] MATH_OUT_DIN = MATH_ACC[47:16];
	wire         MATH_OUT_WE = MATH_RES_DONE;
	wire [ 1: 0] MATH_OUT0_RA = !MATH_WORK_BANK && MATH_ON ? MATH_MROW : A[3:2];
	wire [ 1: 0] MATH_OUT1_RA =  MATH_WORK_BANK && MATH_ON ? MATH_MROW : A[3:2];
	bit  [31: 0] MATH_OUT0_DO,MATH_OUT1_DO;
	MADAM_MATH_VECTOR MATH_OUT0 (.CLK(CLK), .WA(MATH_OUT_WA), .DIN(MATH_OUT_DIN), .WE(MATH_OUT_WE & ~MATH_WORK_BANK & CE_R), .RA(MATH_OUT0_RA), .DOUT(MATH_OUT0_DO));
	MADAM_MATH_VECTOR MATH_OUT1 (.CLK(CLK), .WA(MATH_OUT_WA), .DIN(MATH_OUT_DIN), .WE(MATH_OUT_WE &  MATH_WORK_BANK & CE_R), .RA(MATH_OUT1_RA), .DOUT(MATH_OUT1_DO));
	
	bit  [31: 0] REG_DO;
	always @(posedge CLK) begin
		if (REG_CTRL_SEL) 
			case ({A[7:2],2'b00})
				8'h00: REG_DO <= REV;
				8'h04: REG_DO <= MSYS;
				8'h08: REG_DO <= MCTL;
				8'h28: REG_DO <= {24'h000000,SE_STAT,4'h0};
				default: REG_DO <= '0;
			endcase
		else if (REG_DMA_SEL)
			REG_DO <= AG_MDTO;
		else if (REG_MATRIX_SEL)
			     if (                   A[7:0] <= 8'h3F) REG_DO <= MATRIX_DO;
			else if (A[7:0] >= 8'h40 && A[7:0] <= 8'h4F) REG_DO <= !MATH_BANK ? VECTOR0_DO : VECTOR1_DO;
			else if (A[7:0] >= 8'h50 && A[7:0] <= 8'h5F) REG_DO <= VECTOR1_DO;
			else if (A[7:0] >= 8'h60 && A[7:0] <= 8'h6F) REG_DO <= !MATH_BANK ? MATH_OUT0_DO : MATH_OUT1_DO;
			else
				case ({A[7:2],2'b00})
					8'h80:   REG_DO <= MATH_DIV_N[63:32];
					8'h84:   REG_DO <= MATH_DIV_N[31: 0];
					default: REG_DO <= '0;
				endcase
		else if (REG_MATH_SEL)
			case ({A[3:2],2'b00})
				4'h0,
				4'h4: REG_DO <= {28'h0000000,MATH_CTRL};
				4'h8: REG_DO <= {31'h00000000,MATH_ON};
				4'hC: REG_DO <= {26'h0000000,MATH_MODE};
				default: REG_DO <= '0;
			endcase
		else
			REG_DO <= '0;
	end
	
	//The bounds of the memory banks, from MSYS: taken into registers from the value MSYS has after the clock (timing: MSYS is
	//written seldom, but its decode into the bounds was at the start of the path to the RAS and the SDRAM); the same bounds as
	//computed from MSYS at once
	wire [31: 0] MSYS_NX = !RST_N ? 32'h00000029 : (CE_R && REG_CTRL_SEL && nRW && A[7:2] == 6'd1) ? CPU_DI : MSYS;
	bit  [23: 0] DRAM0_END,DRAM1_START,DRAM1_END,VRAM_START,VRAM_END;
	always @(posedge CLK) begin
		bit  [23: 0] d0e,d1s,d1e,vs;
		case (MSYS_NX[4:3])
			2'b00: begin d0e = 24'h000000; d1s = 24'h000000; end
			2'b01: begin d0e = 24'h0FFFFF; d1s = 24'h100000; end
			2'b10: begin d0e = 24'h3FFFFF; d1s = 24'h400000; end
			2'b11: begin d0e = 24'hDFFFFF; d1s = 24'hE00000; end//??
		endcase
		case (MSYS_NX[6:5])
			2'b00: begin d1e = d1s + 24'h000000; vs = d1s + 24'h000000; end
			2'b01: begin d1e = d1s + 24'h0FFFFF; vs = d1s + 24'h100000; end
			2'b10,
			2'b11: begin d1e = d1s + 24'h3FFFFF; vs = d1s + 24'h400000; end
		endcase
		DRAM0_END <= d0e;
		DRAM1_START <= d1s;
		DRAM1_END <= d1e;
		VRAM_START <= vs;
		VRAM_END <= vs + 24'h0FFFFF;
	end
	wire CPU_DRAM0_SEL = (A[31:24] == 8'h00 && A[23:0] >= 32'h00000000 && A[23:0] <= DRAM0_END && |MSYS[4:3] && !BOOT_ROM);
	wire CPU_DRAM1_SEL = (A[31:24] == 8'h00 && A[23:0] >= DRAM1_START  && A[23:0] <= DRAM1_END && |MSYS[6:5] && !BOOT_ROM);
	wire CPU_VRAM_SEL  = (A[31:24] == 8'h00 && A[23:0] >= VRAM_START   && A[23:0] <= VRAM_END              );
	wire CPU_CLIO_SEL = (A[31:20] == 12'h034);
	wire CPU_SLOW_SEL = (A[31:20] == 12'h030 || A[31:20] == 12'h031 || (A[31:20] == 12'h000 && BOOT_ROM));
	wire CPU_SPORT_SEL = (A[31:20] == 12'h032);
	//(a register, timing; with the CPU's address before the clock: right whenever the CPU has a RAS there, see MADAM_AG)
	bit  SPORT_CPU_R;
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) SPORT_CPU_R <= 0;
		else SPORT_CPU_R <= CPU_SPORT_SEL && CPU_GRANT_NX;
	end
	assign SPORT_CPU = SPORT_CPU_R;
	//the CPU's address is in the VRAM or its serial port (the arbiter keeps it off the bus while the VRAM is busy)
	wire CPU_VRAM_ACC = CPU_VRAM_SEL || (A[31:20] == 12'h032);

	MADAM_ARB ARB
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),
		
		.CE_F(CE_F),
		.CE_R(CE_R),
		
		.PHASE1(PHASE1),
		.PHASE2(PHASE2),
		
		.CPU_GRANT(CPU_GRANT),
		.CPU_READY(CPU_READY),
		.CPU_AG_CTL(CPU_AG_CTL),
		.CPU_VRAM_ACC(CPU_VRAM_ACC),
		.VRAM_SP_BUSY(VRAM_SP_BUSY),
		.CPU_SP_HOLD(DISP_SOON && A[31:20] == 12'h032),	//fix_vdl
		
		.PBI(AG_PBI),
		
		.CLIO_REQ(CLIO_REQ),
		.CLIO_BUSY(CREADY_N),
		.EXTP_REQ(EXTP_REQ),
		.EXTP_ACK(EXTP_ACK),
		.EXTP_GRANT(EXTP_GRANT),
		.EXTP_AG_CTL(EXTP_AG_CTL),
		.EXTP_NEXT(EXTP_NEXT),
		
		.SCOBLD_REQ(SCOBLD_REQ),
		.SCOB_SEL(SCOB_SEL),
		.SPRDATA_REQ(SPRDATA_REQ),
		.SPR_SEL(SPR_SEL),
		.SPRDRAW_REQ(SPRDRAW_REQ),
		.CFB_SEL(CFB_SEL),
		.CFB_SUSPEND(CFB_SUSPEND),
		.SPRPAUS_REQ(SPRPAUS_REQ),
		.SPREND_REQ(SPREND_REQ),
		.SE_ACK(SE_ACK),
		.SE_GRANT(SE_GRANT),
		.SE_AG_CTL(SE_AG_CTL),
		
		.CLUTWR_REQ(CLUTWR_REQ),
		.CLUTWR_ACK(CLUTWR_ACK),
		.VIDOUT_REQ(VIDOUT_REQ),
		.VIDOUT_ACK(VIDOUT_ACK),
		.VIDMID_REQ(VIDMID_REQ),
		.VIDMID_CURR(VIDMID_CURR),
		.VIDMID_FIRST(VIDMID_FIRST),
		.SPORT_GRANT(SPORT_GRANT),
		.SPORT_AG_CTL(SPORT_AG_CTL),
		
		.PLAYER_REQ(PLAYER_REQ),
		.REFRESH_REQ(REFRESH_REQ),
		.PLAYER_GRANT(PLAYER_GRANT),
		.PLAYER_AG_CTL(PLAYER_AG_CTL),
		
		.BUS_STATE(BUS_STATE),
		.BUS_PB(BUS_PB),
		.DMA_CTL(DMA_CTL),
		.CPU_GRANT_NX(CPU_GRANT_NX),
		.DMA_CTL2_NX(DMA_CTL2_NX),
		.PHASE1_D(PHASE1_D),
		.PHASE2_D(PHASE2_D),
		.CPU_GRANT_D(CPU_GRANT_D),
		.EXTP_GRANT_D(EXTP_GRANT_D),
		.SE_GRANT_D(SE_GRANT_D),
		.PLAYER_GRANT_D(PLAYER_GRANT_D),
		.DMA_ADDR_SEL_D(DMA_ADDR_SEL_D),

		.DBG_EXT(DBG_EXT)
	);
	
	MADAM_CPUIF CPUIF
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),
		
		.CE_R(CE_R),
		.CE_F(CE_F),
		
		.PHASE1(PHASE1),
		.PHASE2(PHASE2),
		.PHASE2_D(PHASE2_D),

		.A(A),
		.nRW(nRW),
		.nWB(nWB),
		.nMREQ(nMREQ),
		.SEQ(SEQ),
		.nOPC(nOPC),
		.nTRANS(nTRANS),
		.LOCK(LOCK),
		.DBE(DBE),
		.nRES(nCPURES),
		.MCLK_PH1(MCLK_PH1),
		.MCLK_PH2(MCLK_PH2),
		
		.GRANT(CPU_GRANT),
		.READY(CPU_READY),
		.ACCESS(CPU_ACCESS),
		.START(CPU_START),
		.WE(CPU_WE),
		.ACCESS_NX(CPU_ACCESS_NX),
		.START_NX(CPU_START_NX),
		.MERGE_NX(CPU_MERGE_NX),
		.WE_NX(CPU_WE_NX),
		.AG_PBI(AG_PBI),
		.AG_CTL(CPU_AG_CTL),
		
		.SLOW_SEL(0/*CPU_SLOW_SEL*/),
		.CLIO_SEL(CPU_CLIO_SEL),
		.CLIO_RDY(~CREADY_N),
		.WAIT(0)
	);
	
	MADAM_EXTPIF EXTPIF
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),
		
		.CE_R(CE_R),
		.CE_F(CE_F),
		
		.MCLK_PH1(MCLK_PH1),
		.MCLK_PH2(MCLK_PH2),
		.CPU_GRANT(CPU_GRANT),
		.CPU_RW(nRW),
		.CPU_SEL(CPU_CLIO_SEL),
		
		.MDTI(AG_MDTO),
		.BUS_STATE(BUS_STATE),
		.BUS_PB(BUS_PB),
		.GRANT(EXTP_GRANT),
		.DMA_REG_OVF(AG_REG_OVF),
		.DMA_REG_ZERO(AG_REG_ZERO),
		.AG_PBI(AG_PBI),
		.AG_CTL(EXTP_AG_CTL),
		
		.CPU_REQ(CLIO_REQ),
		.DMA_REQ(EXTP_REQ),
		.DMA_ACK(EXTP_ACK),
		.NEXT(EXTP_NEXT),
		
		.PLAYER_INT(PLAYER_INT),
		
		.H_CNT(H_CNT),
		.V_CNT(V_CNT),
		.FORCE_CLUT(),
		
		.VCE(VCE),
		.DMAREQ(DMAREQ),
		.DMACH(DMACH),
		.CCODE(CLC),
		.CREADY_N(CREADY_N),
		.PCSC(PCSC)
	);
	
	bit  [31: 0] A_FF;
	bit          A_LATCH;
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			A_LATCH <= 1;
			A_FF <= '0;
		end
		else begin
			A_LATCH <= MCLK_PH2;
			if (A_LATCH) begin
				A_FF <= A;
			end
		end
	end
	
	MADAM_AG AG
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),
		
		.CE_F(CE_F),
		.CE_R(CE_R),
		
		.PHASE1(PHASE1),
		.PHASE2(PHASE2),
		
		.PHASE1_D(PHASE1_D),
		.PHASE2_D(PHASE2_D),
		.CPU_GRANT_D(CPU_GRANT_D),
		.EXTP_GRANT_D(EXTP_GRANT_D),
		.SE_GRANT_D(SE_GRANT_D),
		.PLAYER_GRANT_D(PLAYER_GRANT_D),
		.DMA_ADDR_SEL_D(DMA_ADDR_SEL_D),

		.CPU_ADDR(A_FF[23:2]),
		.CPU_ADDR_NX(A_LATCH ? A[14:13] : A_FF[14:13]),
		.CPU_ACCESS_NX(CPU_ACCESS_NX),
		.CPU_START_NX(CPU_START_NX),
		.CPU_MERGE_NX(CPU_MERGE_NX),
		.CPU_WE_NX(CPU_WE_NX),
		.CPU_DRAM0_SEL(CPU_DRAM0_SEL),
		.CPU_DRAM1_SEL(CPU_DRAM1_SEL),
		.CPU_VRAM_SEL(CPU_VRAM_SEL),
		.CPU_SPORT_SEL(CPU_SPORT_SEL),
		.CPU_WE(CPU_WE),

		.MEM_SIZE(MSYS[6:0]),
		.MEM_SIZE_NX(MSYS_NX[6:0]),
		.DRAM_EN(~BOOT_ROM),
		
		.SE_ADDR_A_D(SE_ADDR_A_D),
		.SE_ADDR_B_D(SE_ADDR_B_D),
		.SE_WRITE_A_D(SE_WRITE_A_D),
		.SE_WRITE_B_D(SE_WRITE_B_D),
		.SE_DRAW_B_D(SE_DRAW_B_D),

		.LINE0(SPORT_LINE0),
		.CLUTWR_FORCE(CLUTWR_FORCE),
		.VIDOUT_PFL(VIDOUT_PFL),
		.LMIDLINE_REQ(LMIDLINE_REQ),
		.RMIDLINE_REQ(RMIDLINE_REQ),
		
		.MADR(MADR),
		.MDTI(DI),
		.MDTO(AG_MDTO),
		.MWR(MWR),
		.BUS_STATE(BUS_STATE),
		.DMA_CTL(DMA_CTL),
		.CPU_GRANT_NX(CPU_GRANT_NX),
		.DMA_CTL2_NX(DMA_CTL2_NX),
		.PBI(AG_PBI),
		.REG_OVF(AG_REG_OVF),
		.REG_ZERO(AG_REG_ZERO),
		
		.LA(LA),
		.LRAS0_N(LRAS0_N),
		.LRAS2_N(LRAS2_N),
		.LRAS3_N(LRAS3_N),
		.LCAS_N(LCAS_N),
		.LWE_N(LWE_N),
		.LOE_N(LOE_N),
		.LDSF(LDSF),
		.LQSF(LQSF),
		.LCODE(LCODE),
		.CFB_RD(CFB_RD),
		.RA(RA),
		.RRAS0_N(RRAS0_N),
		.RRAS2_N(RRAS2_N),
		.RRAS3_N(RRAS3_N),
		.RCAS_N(RCAS_N),
		.RWE_N(RWE_N),
		.ROE_N(ROE_N),
		.RDSF(RDSF),
		.RQSF(RQSF),
		.RCODE(RCODE)
	);
	
`ifdef DEBUG
	assign DBG_LA = {LA,2'b00};
	assign DBG_RA = {RA,2'b00};
`endif
	
	MADAM_SE SE
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),

		.CE_R(CE_R),
		.CE_F(CE_F),
		.CE_RP(CE_RP),

		.CPU_DI(CPU_DI),
		.MADR(MADR),
		.MDTI(DI),
		.MDTO(SE_MDTO),
		.MWR(MWR),
		.SEL(REG_SE_SEL),
		.BUS_STATE(BUS_STATE),
		.BUS_PB(BUS_PB),
		.GRANT(SE_GRANT),
		.DMA_REG_ZERO(AG_REG_ZERO),
		.AG_CTL(SE_AG_CTL),
		.CFB_ADDR_A(SE_ADDR_A),
		.CFB_ADDR_B(SE_ADDR_B),
		.CFB_RAS_A(SE_RAS_A),
		.CFB_RAS_B(SE_RAS_B),
		.CFB_WRITE_A(SE_WRITE_A),
		.CFB_WRITE_B(SE_WRITE_B),
		.CFB_READ(SE_READ),
		.CFB_ADDR_A_D(SE_ADDR_A_D),
		.CFB_ADDR_B_D(SE_ADDR_B_D),
		.CFB_WRITE_A_D(SE_WRITE_A_D),
		.CFB_WRITE_B_D(SE_WRITE_B_D),
		.CFB_DRAW_B_D(SE_DRAW_B_D),
		
		.INT_REQ(~MIRQ_N),
		
		.SCOBLD_REQ(SCOBLD_REQ),
		.SCOB_SEL(SCOB_SEL),
		.SPRDATA_REQ(SPRDATA_REQ),
		.SPR_SEL(SPR_SEL),
		.SPRDRAW_REQ(SPRDRAW_REQ),
		.CFB_SEL(CFB_SEL),
		.CFB_SUSPEND(CFB_SUSPEND),
		.SPRPAUS_REQ(SPRPAUS_REQ),
		.SPREND_REQ(SPREND_REQ),
		.ACK(SE_ACK),
		.STAT(SE_STAT),
		
		.DBG_SPR_EN(DBG_SPR_EN),
		.DBG_EXT(DBG_EXT),
		.DBG_WBASE(DBG_WBASE)
	);
	
	MADAM_SPORT SPORT
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),
		
		.CE_R(CE_R),
		.CE_F(CE_F),
		
		.MDTI(DI),
		.BUS_STATE(BUS_STATE),
		.GRANT(SPORT_GRANT),
		.AG_CTL(SPORT_AG_CTL),
		.LMIDLINE_REQ(LMIDLINE_REQ),
		.RMIDLINE_REQ(RMIDLINE_REQ),
		
		.CLUTXEN(MCTL[13]),
		.VSCTXEN(MCTL[14]),
		
		.LINE0(SPORT_LINE0),
		.CLUTWR_REQ(CLUTWR_REQ),
		.DISP_SOON(DISP_SOON),	//fix_vdl
		.CLUTWR_ACK(CLUTWR_ACK),
		.CLUTWR_FORCE(CLUTWR_FORCE),
		.VIDOUT_REQ(VIDOUT_REQ),
		.DISP_PEND(SPORT_DISP_PEND),	//fix_pend
		.VID_LINE(SPORT_VID_LINE),	//fix_late
		.VIDOUT_PFL(VIDOUT_PFL),
		.VIDMID_REQ(VIDMID_REQ),
		.VIDMID_CURR(VIDMID_CURR),
		.VIDMID_FIRST(VIDMID_FIRST),
		.VIDOUT_ACK(VIDOUT_ACK),
		
		.VCE(VCE),
		.PCSC(PCSC),
		.LSC(SPORT_LSC),
		.RSC(SPORT_RSC),
		.SRDY(SRDY),
		
		.FIELD(FIELD),
		.DBG_VCURR(DBG_VCURR),
		.DBG_VCURR_STB(DBG_VCURR_STB),
		.DBG_LS_T(DBG_LS_T),	//line check
		.DBG_LS_STB(DBG_LS_STB),
		.DBG_LS_LATE(DBG_LS_LATE),
		.DBG_LS_RUN(DBG_LS_RUN),
		.DBG_VCNT(DBG_VCNT)
	);
	
	MADAM_PLAYER PLAYER
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),
		
		.CE_R(CE_R),
		.CE_F(CE_F),
		
		.MDTI(DI),
		.MDTO(PLAYER_MDTO),
		.BUS_STATE(BUS_STATE),
		.GRANT(PLAYER_GRANT),
		.DMA_REG_OVF(AG_REG_OVF),
		.AG_CTL(PLAYER_AG_CTL),
		
		.PLAYXEN(MCTL[15]),
		
		.VCE(VCE),
		.H_CNT(H_CNT),
		.V_CNT(V_CNT),
		
		.PLAY_REQ(PLAYER_REQ),
		.PLAY_INT(PLAYER_INT),
		
		.REF_REQ(REFRESH_REQ),
		
		.PBDI(PBDIN),
		.PBDO(PBDOUT),
		.PBCLK(PBCLK)
	);
	assign PB_INT = PLAYER_INT;
	
	bit  [31: 0] SLOW_MDTO;
	//(the selects and the direction of the slow bus are registers, timing: with the CPU's address and direction before the clock and
	//its ACCESS after it; right whenever there is an access, as for the memory banks in MADAM_AG)
	bit          SLOW_SRAM,SLOW_ROM,SLOW_WR;
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) {SLOW_SRAM,SLOW_ROM,SLOW_WR} <= '0;
		else begin
			SLOW_SRAM <= CPU_ACCESS_NX && A[31:20] == 12'h031 && A[19:18] == 2'b01;
			SLOW_ROM <= CPU_ACCESS_NX && CPU_SLOW_SEL && !A[20];
			SLOW_WR <= nRW;
		end
	end
	MADAM_SLOWBUS SLOWBUS
	(
		.CLK(CLK),
		.RST_N(RST_N),
		.EN(EN),
		
		.CE_R(CE_R),
		.CE_F(CE_F),
		
		.SRAM_SEL(SLOW_SRAM),
		.ROM_SEL(SLOW_ROM),
		.WR(SLOW_WR),
		.MDTI(CPU_DI),
		.MDTO(SLOW_MDTO),
		
		.PDI(PDI),
		.PDO(PDO),
		.ROMCS_N(ROMCS_N),
		.SRAMW_N(SRAMW_N),
		.SRAMR_N(SRAMR_N)
	);
	
	always @(posedge CLK) begin
//		if (VCE) begin
			LSC <= SPORT_LSC;
			RSC <= SPORT_RSC;
			VID_LINE <= SPORT_VID_LINE;	//fix_late
			VID_PFL <= VIDOUT_PFL;	//fix_late
//		end
	end
	assign LPSC_N = ~SPORT_LSC;
	assign RPSC_N = ~SPORT_RSC;
	
	assign DO = SE_GRANT ? SE_MDTO : 
//					EXTP_GRANT ? EXTP_MDTO : '0;
					PLAYER_GRANT ? PLAYER_MDTO : '0;
					
	assign CPU_DO = CPU_SLOW_SEL ? SLOW_MDTO :
					    REG_SE_SEL ? SE_MDTO :
	                CPU_REG_SEL ? REG_DO : '0;
					
	assign CLIO_OE = EXTP_GRANT;
	assign SYSRAM_EN = ~BOOT_ROM;
	
	assign PH1 = PHASE1;
	
`ifdef DEBUG
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N)
			FAILED_AREA <= 0;
		else
			FAILED_AREA <= ~((A >= 32'h00000000 && A <= 32'h001FFFFF) || 
								  (A >= 32'h00200000 && A <= 32'h002FFFFF) ||
								  //(A >= 32'h00300000 && A <= 32'h00FFFFFF) ||//?
								  (A >= 32'h03000000 && A <= 32'h030FFFFF) ||
								  (A >= 32'h03100000 && A <= 32'h0310FFFF) ||
								  (A >= 32'h03140000 && A <= 32'h0315FFFF) ||
								  (A >= 32'h03180000 && A <= 32'h0318FFFF) ||
								  (A >= 32'h03200000 && A <= 32'h032FFFFF) ||
								  (A >= 32'h03300000 && A <= 32'h033007FF) ||
								  (A >= 32'h03400000 && A <= 32'h0340C00F));
								  
			DBG_HOOK <= ((A == 32'h000CD5D4 + 32'h24 || 
			              A == 32'h000CD594 + 32'h24 ||
			              A == 32'h000CDD54 + 32'h24 ||
			              A == 32'h000CDD94 + 32'h24 ||
			              A == 32'h000CDDD4 + 32'h24 ||
			              A == 32'h000CD5D4 + 32'h24 ||
			              A == 32'h000CDE14 + 32'h24 ||
			              A == 32'h000CD554 + 32'h24 ||
			              A == 32'h000CD514 + 32'h24 ||
			              A == 32'h000CD5D4 + 32'h24 ||
			              A == 32'h000CD414 + 32'h24 ||
			              A == 32'h000CD4D4 + 32'h24 ||
			              A == 32'h000CD314 + 32'h24 ||
			              A == 32'h000CD494 + 32'h24 ||
			              A == 32'h000CD454 + 32'h24 ||
			              A == 32'h000CD394 + 32'h24 ||
			              A == 32'h000CD354 + 32'h24 ||
			              A == 32'h000CD0D4 + 32'h24 ||
			              A == 32'h000CD3D4 + 32'h24 ||
			              A == 32'h000CD2D4 + 32'h24 ||
			              A == 32'h000CDD14 + 32'h24 ||
			              A == 32'h000CDCD4 + 32'h24 ||
			              A == 32'h000CDC94 + 32'h24 ||
			              A == 32'h000CDC54 + 32'h24 ||
			              A == 32'h000CD254 + 32'h24 ||
			              A == 32'h000CD214 + 32'h24 ||
			              A == 32'h000CD094 + 32'h24 ||
			              A == 32'h000CD294 + 32'h24 ||
			              A == 32'h000CD054 + 32'h24) && DI[31:16] == 16'h0006 && nRW);
	end
`endif

endmodule
