import P3DO_PKG::*; 

module MADAM_AG
(
	input              CLK,
	input              RST_N,
	input              EN,
	
	input              CE_R,
	input              CE_F,
	
	input              PHASE1,
	input              PHASE2,

	//As they will be after a clock with EN and CE_R (the memory signals at the end of this file are worked out a clock ahead)
	input              PHASE1_D,
	input              PHASE2_D,
	input              CPU_GRANT_D,
	input              EXTP_GRANT_D,
	input              SE_GRANT_D,
	input              PLAYER_GRANT_D,
	input              DMA_ADDR_SEL_D,

	//CPU (_NX: after this clock)
	input      [23: 2] CPU_ADDR,
	input      [14:13] CPU_ADDR_NX,
	input              CPU_ACCESS_NX,
	input              CPU_START_NX,
	input              CPU_MERGE_NX,
	input      [ 3: 0] CPU_WE_NX,
	input              CPU_DRAM0_SEL,
	input              CPU_DRAM1_SEL,
	input              CPU_VRAM_SEL,
	input              CPU_SPORT_SEL,		//(from the address alone, without the grant)
	input      [ 3: 0] CPU_WE,
	
	input      [ 6: 0] MEM_SIZE,
	input      [ 6: 0] MEM_SIZE_NX,		//MEM_SIZE after this clock (the bounds below are registers)
	input              DRAM_EN,
	
	//SPRITE
	input      [23: 1] SE_ADDR_A_D,
	input      [23: 1] SE_ADDR_B_D,
	input              SE_WRITE_A_D,
	input              SE_WRITE_B_D,
	input              SE_DRAW_B_D,

	//SPORT
	input              LINE0,
	output             CLUTWR_FORCE,
	output             VIDOUT_PFL,
	output reg         LMIDLINE_REQ,
	output reg         RMIDLINE_REQ,
	
	output     [23: 2] MADR,
	input      [31: 0] MDTI,
	output     [31: 0] MDTO,
	output reg         MWR,
	input BusState_t   BUS_STATE,
	input AddrGenCtl_t DMA_CTL,
	input              CPU_GRANT_NX,		//the arbiter's CPU grant and DMA control of the next clock (the DMA stack word chosen a clock ahead)
	input AddrGenCtl_t DMA_CTL2_NX,
	output reg         PBI,
	output reg         REG_OVF,
	output             REG_ZERO,
	
	//SYSRAM
	output     [23: 2] LA,
	output             LRAS0_N,
	output             LRAS2_N,
	output             LRAS3_N,
	output             LCAS_N,
	output     [ 1: 0] LWE_N,
	output             LOE_N,
	output             LDSF,
	input              LQSF,
	output     [ 3: 0] LCODE,
	output             CFB_RD,
	output     [23: 2] RA,
	output             RRAS0_N,
	output             RRAS2_N,
	output             RRAS3_N,
	output             RCAS_N,
	output     [ 1: 0] RWE_N,
	output             ROE_N,
	output             RDSF,
	input              RQSF,
	output     [ 3: 0] RCODE,

	output reg [23: 0] DBG_REG100,DBG_REG104,DBG_REG110,DBG_REG114,
	output reg [23: 0] DBG_REG120,DBG_REG124,DBG_REG128,DBG_REG12C,
	output reg         DBG_HOOK
);
	 	
	bit  [23: 2] ADDR_SRC_OUT;
	bit  [23: 2] ADDR_FF_1,ADDR_FF_2;
	bit  [23: 2] OFFS_FF;
	bit  [ 9: 0] BYPASS_FF;
	bit  [23: 2] ADDER_OUT;
	
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			BYPASS_FF <= '0;
		end
		else if (EN && CE_R) begin
			if (DMA_CTL.BYPASS_EN)
				BYPASS_FF <= !DMA_CTL.BPP_SEL ? MDTI[25:16] : {2'b00,MDTI[31:24]};
		end
	end 
	
	wire [23: 2] LOAD_OUT = DMA_CTL.LOAD_OFFSET_SEL ? {12'h000,BYPASS_FF} : MDTI[23: 2];
	
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			OFFS_FF <= '0;
		end
		else if (EN && CE_R) begin
//			if (PHASE2)
				OFFS_FF <= LOAD_OUT;
		end
	end 
	
	wire [23: 2] DMA_STACK_IN = DMA_CTL.DMA_ZERO_SEL ? '0 :
	                            DMA_CTL.DMA_OWN_SEL  ? ADDER_OUT :
								                              LOAD_OUT;
		
	bit  [ 1: 0] DMA_ADDR_FF_0;
	bit  [ 6: 2] DMA_ADDR_FF_1;
	
	wire [ 6: 0] DMA_REG_ADDR = DMA_CTL.DMA_GROUP_ADDR_SEL ? DMA_CTL.DMA_GROUP_ADDR : ADDR_SRC_OUT[8:2];
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			DMA_ADDR_FF_0 <= '0;
			DMA_ADDR_FF_1 <= '0;
		end
		else if (EN && CE_R) begin
			if (DMA_CTL.DMA_GROUP_HOLD)
				DMA_ADDR_FF_1 <= DMA_REG_ADDR[6:2];
			DMA_ADDR_FF_0 <= DMA_REG_ADDR[1:0];
		end
	end 
	wire [ 6: 0] DMA_STACK_RADDR = {DMA_ADDR_FF_1,DMA_CTL.DMA_REG_READ_SEL ? DMA_CTL.DMA_REG_READ_CTL : DMA_ADDR_FF_0};
	wire [ 6: 0] DMA_STACK_WADDR = DMA_CTL.DMA_REG_WRITE_SEL ? {DMA_ADDR_FF_1,DMA_ADDR_FF_0} : {DMA_ADDR_FF_1[6:3],DMA_CTL.DMA_REG_WRITE_CTL};
	wire         DMA_STACK_WE = DMA_CTL.DMA_REG_WRITE_EN;

	//The stack is read a clock ahead (timing, the same words): the word of the read address the next clock has is read into a
	//register, with the word written in this clock (see MADAM_DMA_STACK_PR). That address after the clock: the group DMA_ADDR_FF_1
	//will hold, and the low bits DMA_STACK_RADDR will choose then, from the arbiter's CPU grant and DMA control of the next clock
	//(the CPU's control never sets DMA_REG_READ_SEL, so DMA_CTL chooses READ_CTL only with DMA_CTL2 and no CPU grant)
	wire [ 6: 2] DMA_GRP_NEXT = !RST_N ? 5'd0 : (EN && CE_R && DMA_CTL.DMA_GROUP_HOLD) ? DMA_REG_ADDR[6:2] : DMA_ADDR_FF_1;
	wire [ 1: 0] DMA_FF0_NEXT = !RST_N ? 2'd0 : (EN && CE_R) ? DMA_REG_ADDR[1:0] : DMA_ADDR_FF_0;
	wire [ 1: 0] DMA_LOW_NEXT = (!CPU_GRANT_NX && DMA_CTL2_NX.DMA_REG_READ_SEL) ? DMA_CTL2_NX.DMA_REG_READ_CTL : DMA_FF0_NEXT;
	wire [21: 0] DMA_STACK_Q;
	MADAM_DMA_STACK_PR DMA_STACK
	(
		.CLK(CLK),
		.CE(CE_R),
		.EN(EN),

		.WADDR(DMA_STACK_WADDR),
		.DIN(DMA_STACK_IN),
		.WE(DMA_STACK_WE),

		.RGRP(DMA_GRP_NEXT),
		.RLOW(DMA_LOW_NEXT),
		.Q(DMA_STACK_Q)
	);
	wire [23: 2] DMA_STACK_OUT = DMA_STACK_Q;
	
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			DBG_REG100 <= '0;
			DBG_REG104 <= '0;
			DBG_REG110 <= '0;
			DBG_REG114 <= '0;
			DBG_REG120 <= '0;
			DBG_REG124 <= '0;
			DBG_REG128 <= '0;
			DBG_REG12C <= '0;
			DBG_HOOK <= 0;
		end
		else if (EN && CE_R) begin
			if (DMA_STACK_WE) begin
				case (DMA_STACK_WADDR)
					7'h40: DBG_REG100 <= {DMA_STACK_IN,2'b00};
					7'h41: DBG_REG104 <= {DMA_STACK_IN,2'b00};
					
					7'h44: DBG_REG110 <= {DMA_STACK_IN,2'b00};
					7'h45: DBG_REG114 <= {DMA_STACK_IN,2'b00};
					
					7'h48: DBG_REG120 <= {DMA_STACK_IN,2'b00};
					7'h49: begin DBG_REG124 <= {DMA_STACK_IN,2'b00}; if ({DMA_STACK_IN,2'b00} == 24'h000020) DBG_HOOK <= 1; end
					7'h4A: DBG_REG128 <= {DMA_STACK_IN,2'b00};
					7'h4B: DBG_REG12C <= {DMA_STACK_IN,2'b00};
				endcase
			end
		end
	end 
	
	wire [23: 2] ADDR_SRC_TEMP = DMA_CTL.CPU_ADDR_SEL ? CPU_ADDR :
	                             //DMA_CTL.SPR_ADDR_SEL ? SE_ADDR_A[23:2] :
								                               ADDR_FF_2;
	assign ADDR_SRC_OUT = DMA_CTL.DMA_ADDR_SEL ? DMA_STACK_OUT : ADDR_SRC_TEMP;
	
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			ADDR_FF_1 <= '0;
		end
		else if (EN && CE_R) begin
			ADDR_FF_1 <= ADDR_SRC_OUT;
		end
	end 

	always_comb begin
		bit  [21: 0] ADD_A,ADD_B;
		
		case (DMA_CTL.DMA_ADDER_CTL)
			4'b0111: ADD_A = {ADDR_FF_1[23:10],8'b00000000};	//slip half page
			default: ADD_A = ADDR_FF_1;
		endcase
		case (DMA_CTL.DMA_ADDER_CTL)
			4'b0000: ADD_B = 22'h000000;	//+0
			4'b0001: ADD_B = 22'h000001;	//+1
			4'b0010: ADD_B = 22'h3FFFFF;	//-1
			4'b0101: ADD_B = OFFS_FF;		//+OFFS
			4'b0110: ADD_B = OFFS_FF + 22'd1;		//+OFFS+1
			4'b0111: ADD_B = 22'h000100;	//+256 (+ half page)
			4'b1000: ADD_B = 22'h000140;	//+320
			4'b1001: ADD_B = 22'h000180;	//+384
			4'b1010: ADD_B = 22'h000200;	//+512
			4'b1011: ADD_B = 22'h000280;	//+640
			4'b1100: ADD_B = 22'h000400;	//+1024
			4'b1101: ADD_B = 22'h000140;	//+320
			4'b1110: ADD_B = 22'h000140;	//+320
			4'b1111: ADD_B = 22'h000140;	//+320
			default: ADD_B = 22'h000000;
		endcase
		ADDER_OUT = ADD_A + ADD_B;
	end
	
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			ADDR_FF_2 <= '0;
		end
		else if (EN && CE_R) begin
			ADDR_FF_2 <= ADDER_OUT;
		end
	end 
	
	assign MADR = ADDR_FF_1;
	assign MDTO = {8'h00,ADDR_FF_1,2'b00};
	assign MWR = |CPU_WE;
	
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			PBI <= 0;
		end
		else if (EN && CE_R) begin
			if (PHASE1)
				PBI <= &ADDR_SRC_OUT[10:2];
		end
	end 
	
	//REG_ZERO: the last value written to the DMA stack is zero. The value is kept and tested after the
	//register (same result every cycle): the 22-bit test was the end of a 10 ns path from the DDR3 read cache.
	bit  [23: 2] REG_LAST;
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			REG_LAST <= 22'h000001;
		end
		else if (EN && CE_R) begin
			if (DMA_STACK_WE) begin
				REG_LAST <= DMA_STACK_IN;
				REG_OVF <= DMA_STACK_IN[23];
			end
		end
	end
	assign REG_ZERO = ~|REG_LAST;
	
	BusState_t BUS_STATE_FF;
	always @(posedge CLK or negedge RST_N) begin		
		if (!RST_N) begin
			BUS_STATE_FF <= BUS_IDLE;
		end
		else if (EN && CE_R) begin
			BUS_STATE_FF <= BUS_STATE;
		end
	end 
	
	bit         PFL/*,CFL*/;
	bit         CF;
	bit         CURR1_LATCH,CURR_FETCHED;
	bit         V480;
	//PFL after a clock with CE_R
	wire        PFL_D = BUS_STATE_FF == VID_PREINIT1 &&  CURR_FETCHED ? CURR1_LATCH & ~V480 :
	                    BUS_STATE_FF == VID_INIT1    && !CURR_FETCHED ? ~PFL & ~V480 : PFL;
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			PFL <= 0;
//			CFL <= 1;
			CF <= 0;
			CURR_FETCHED <= 0;
		end
		else if (EN && CE_R) begin
			case (BUS_STATE_FF)
				BUS_IDLE: begin
					if (ADDR_SRC_OUT[8:2] == 7'h60 && DMA_CTL.DMA_REG_WRITE_EN) begin
						CF <= 1;
					end
				end
				
				CLUT_CTRL0: begin
					CF <= 0;
				end
				
				CLUT_CTRL1: begin
					V480 <= MDTI[19];
				end
				
				CLUT_CURR1: begin
					CURR1_LATCH <= MDTI[1];
					CURR_FETCHED <= 1;
				end
				
				VID_INIT1: begin
					CURR_FETCHED <= 0;
				end
				
				VID_CURR1: begin
//					CFL <= ~PFL;
				end
				
				default:;
			endcase
			PFL <= PFL_D;
		end
	end
	assign VIDOUT_PFL = PFL;
	assign CLUTWR_FORCE = CF;
	
	always @(posedge CLK or negedge RST_N) begin
		bit         LQSF_SYNC,RQSF_SYNC;
		bit         LQSF_OLD,RQSF_OLD;
		
		if (!RST_N) begin
			LMIDLINE_REQ <= 0;
			RMIDLINE_REQ <= 0;
		end
		else if (EN && CE_R) begin
			{RQSF_SYNC,LQSF_SYNC} <= {RQSF,LQSF};
			
			{RQSF_OLD,LQSF_OLD} <= {RQSF_SYNC,LQSF_SYNC};
			LMIDLINE_REQ <= 0;
			if (LQSF_SYNC ^ LQSF_OLD)
				LMIDLINE_REQ <= 1;
				
			RMIDLINE_REQ <= 0;
			if (RQSF_SYNC ^ RQSF_OLD)
				RMIDLINE_REQ <= 1;
		end
	end 
	
	//(the bounds taken into registers from MEM_SIZE after the clock, MEM_SIZE_NX: the same bounds as computed from MEM_SIZE at once,
	//without that decode on the path from the address compares to the RAS and the SDRAM)
	bit  [23: 0] DRAM0_END,DRAM1_START,DRAM1_END,VRAM_START,VRAM_END;
	always @(posedge CLK) begin
		bit  [23: 0] d0e,d1s,d1e,vs;
		case (MEM_SIZE_NX[4:3])
			2'b00: begin d0e = 24'h000000; d1s = 24'h000000; end
			2'b01: begin d0e = 24'h0FFFFF; d1s = 24'h100000; end
			2'b10: begin d0e = 24'h3FFFFF; d1s = 24'h400000; end
			2'b11: begin d0e = 24'hDFFFFF; d1s = 24'hE00000; end
		endcase
		case (MEM_SIZE_NX[6:5])
			2'b00: begin d1e = d1s + 24'h000000; vs = d1s + 24'h000000; end
			2'b01: begin d1e = d1s + 24'h0FFFFF; vs = d1s + 24'h100000; end
			2'b10,
			2'b11: begin d1e = d1s + 24'h3FFFFF; vs = d1s + 24'h400000; end
		endcase
		DRAM0_END <= d0e;
		DRAM1_START <= d1s;
		DRAM1_END <= d1e;
		VRAM_START <= vs;
		VRAM_END <= vs + 24'h100000;
	end

	//The memory signals (RAS, CAS, WE, OE, DSF, CODE, address). The memory controllers take them on clk_mem, the first time 10 ns
	//after the clock that changes them, so they are registers loaded with the value they have after the clock: each is worked out
	//in the 20 ns before, from what the bus state, the phases, the grants, the cel engine's addresses and the CPU interface will be
	//then (_D: after a clock with EN and CE_R; _NX: after this clock). At every clock they are the signals that were worked out
	//after it before. Left for after the clock: the word of the DMA stack (it comes too late to be used a clock ahead), CPU_ADDR in
	//a merged I-S cycle, CE_R / CE_F in a frame buffer cycle.
	//The bank of a CPU access is the one of the CPU address before the clock. That address changes its bank only with a cycle that
	//does not start with an access (STRETCH, EXTRA or BREAK come first), so the bank is right whenever ACCESS or START is.

	//The bank of an address, compared as whole megabytes: the starts and VRAM_END end in 20 zero bits, the DRAM ends in 20 one bits
	//(in zeros for a bank of size 0); the word at VRAM_END is taken as VRAM. Bit 0 DRAM0, bit 1 DRAM1, bit 2 VRAM.
	function automatic [ 2: 0] BANKS(input [23: 2] a);
		reg z;
		begin
			z = (a[19:2] == 18'd0);
			BANKS[0] =                                   (a[23:20] < DRAM0_END[23:20] || (a[23:20] == DRAM0_END[23:20] && (DRAM0_END[19] || z)));
			BANKS[1] = a[23:20] >= DRAM1_START[23:20] && (a[23:20] < DRAM1_END[23:20] || (a[23:20] == DRAM1_END[23:20] && (DRAM1_END[19] || z)));
			BANKS[2] = a[23:20] >= VRAM_START[23:20]  && (a[23:20] < VRAM_END[23:20]  || (a[23:20] == VRAM_END[23:20]  && z));
		end
	endfunction

	//The bus cycle after a clock with CE_R
	wire         NST_START =  (BUS_STATE == EXTP_INIT1 || BUS_STATE == EXTP_INIT3 ||
	                           BUS_STATE == PLAY_INIT1 || BUS_STATE == PLAY_INIT3 || BUS_STATE == REF_INIT1 ||
	                           BUS_STATE == SCOB_INIT1 || BUS_STATE == SCOB_NEXT_REL1 || BUS_STATE == SCOB_SOURCE_REL1 || BUS_STATE == SCOB_PIPPTR_REL1 ||
	                           BUS_STATE == SCOB_INIT3 || BUS_STATE == SCOB_INIT5 || BUS_STATE == SCOB_INIT7 ||
	                           BUS_STATE == SPR_INIT1 || BUS_STATE == SPR_INIT3);
	wire         NST_ACCESS = (BUS_STATE == EXTP_READ0 || BUS_STATE == EXTP_READ1 ||
	                           BUS_STATE == EXTP_WRITE0 || BUS_STATE == EXTP_WRITE1 ||
	                           BUS_STATE == PLAY_READ0 || BUS_STATE == PLAY_READ1 ||
	                           BUS_STATE == PLAY_WRITE0 || BUS_STATE == PLAY_WRITE1 ||
	                           BUS_STATE == SCOB_FLAG0 || BUS_STATE == SCOB_FLAG1 ||
	                           BUS_STATE == SCOB_NEXT0 || BUS_STATE == SCOB_NEXT1 ||
	                           BUS_STATE == SCOB_SOURCE0 || BUS_STATE == SCOB_SOURCE1 ||
	                           BUS_STATE == SCOB_PIPPTR0 || BUS_STATE == SCOB_PIPPTR1 ||
	                           BUS_STATE == SCOB_XPOS0 || BUS_STATE == SCOB_XPOS1 ||
	                           BUS_STATE == SCOB_YPOS0 || BUS_STATE == SCOB_YPOS1 ||
	                           BUS_STATE == SCOB_DX0 || BUS_STATE == SCOB_DX1 ||
	                           BUS_STATE == SCOB_DY0 || BUS_STATE == SCOB_DY1 ||
	                           BUS_STATE == SCOB_LINEDX0 || BUS_STATE == SCOB_LINEDX1 ||
	                           BUS_STATE == SCOB_LINEDY0 || BUS_STATE == SCOB_LINEDY1 ||
	                           BUS_STATE == SCOB_DDX0 || BUS_STATE == SCOB_DDX1 ||
	                           BUS_STATE == SCOB_DDY0 || BUS_STATE == SCOB_DDY1 ||
	                           BUS_STATE == SCOB_PPMP0 || BUS_STATE == SCOB_PPMP1 ||
	                           BUS_STATE == SCOB_PRE00 || BUS_STATE == SCOB_PRE01 ||
	                           BUS_STATE == SCOB_PRE10 || BUS_STATE == SCOB_PRE11 ||
	                           BUS_STATE == SCOB_PIP0 || BUS_STATE == SCOB_PIP1 ||
	                           BUS_STATE == SPR_OFFS0 || BUS_STATE == SPR_OFFS1 ||
	                           BUS_STATE == SPR_OFFS2 || BUS_STATE == SPR_OFFS3 ||
	                           BUS_STATE == SPR_DATA0 || BUS_STATE == SPR_DATA1 ||
	                           BUS_STATE == CFB_READ0 || BUS_STATE == CFB_READ1 ||
	                           BUS_STATE == CFB_WRITE0 || BUS_STATE == CFB_WRITE1);
	wire         NST_WRITE  = (BUS_STATE == EXTP_WRITE0 || BUS_STATE == EXTP_WRITE1 || BUS_STATE == PLAY_WRITE0 || BUS_STATE == PLAY_WRITE1);
	wire         NST_REF    = (BUS_STATE == REF_INIT1 || BUS_STATE == REF_WRITE0 || BUS_STATE == REF_WRITE1 || BUS_STATE == REF_WRITE2 || BUS_STATE == REF_WRITE3);
	wire         NST_CFB_S  = (BUS_STATE == CFB_INIT1);
	wire         NST_CFB_R  = (BUS_STATE == CFB_READ0 || BUS_STATE == CFB_READ1);
	wire         NST_CFB_W  = (BUS_STATE == CFB_WRITE0 || BUS_STATE == CFB_WRITE1);
	wire         NST_CLUT   = (BUS_STATE == CLUT_INIT1);
	wire         NST_CLRW   = (BUS_STATE == CLUT_CTRL0 || BUS_STATE == CLUT_CTRL1 ||
	                           BUS_STATE == CLUT_CURR0 || BUS_STATE == CLUT_CURR1 ||
	                           BUS_STATE == CLUT_PREV0 || BUS_STATE == CLUT_PREV1 ||
	                           BUS_STATE == CLUT_NEXT0 || BUS_STATE == CLUT_NEXT1);
	wire         NST_PREV_T = (BUS_STATE == CLUT_TRANSFER0 || BUS_STATE == CLUT_TRANSFER1 || BUS_STATE == VID_PREV0 || BUS_STATE == VID_PREV1);
	wire         NST_CURR_T = (BUS_STATE == CLUT_TRANSFER0 || BUS_STATE == CLUT_TRANSFER1 || BUS_STATE == VID_CURR0 || BUS_STATE == VID_CURR1);
	wire         NST_PREV_S = (BUS_STATE == CLUT_MIDTRANS0 || BUS_STATE == CLUT_MIDTRANS1 || BUS_STATE == VID_MIDPREV0 || BUS_STATE == VID_MIDPREV1);
	wire         NST_CURR_S = (BUS_STATE == CLUT_MIDTRANS0 || BUS_STATE == CLUT_MIDTRANS1 || BUS_STATE == VID_MIDCURR0 || BUS_STATE == VID_MIDCURR1);

	//whose cycle it is: the cel engine in the frame buffer, another DMA, the CPU, the serial port
	wire         N_DMA  = SE_GRANT_D || EXTP_GRANT_D || PLAYER_GRANT_D;
	wire         N_CFB  = SE_GRANT_D && (NST_CFB_S || NST_CFB_R || NST_CFB_W);
	wire         N_AG   = N_DMA && !N_CFB;
	wire         N_CPU  = !N_DMA && CPU_GRANT_D;
	wire         N_SP   = !N_DMA && !CPU_GRANT_D;

	//DMA: the bank of AOUT (PHASE1: the DMA stack or ADDR_FF_2, PHASE2: ADDR_COL_FF). That of the stack is compared after the clock
	wire         N_AG_ANY = N_AG && (NST_START || NST_ACCESS || NST_REF);
	wire         N_STACK  = PHASE1_D && DMA_ADDR_SEL_D;
	wire [ 2: 0] N_AG_BANK = N_STACK ? 3'b000 : BANKS(PHASE1_D ? ADDER_OUT : ADDR_SRC_OUT);
	wire         D0_ON = |MEM_SIZE[4:3] && DRAM_EN;
	wire         D1_ON = |MEM_SIZE[6:5] && DRAM_EN;

	//the cel engine's two corner engines
	wire         N_CFB_SB = (NST_CFB_S && SE_DRAW_B_D) || SE_WRITE_B_D;											//the bank: engine B's address
	wire         N_CFB_AB = (NST_CFB_S && SE_DRAW_B_D) || (SE_WRITE_B_D && (PHASE2_D || !SE_WRITE_A_D));	//the address: engine B's
	wire [ 2: 0] N_CFB_BANK = N_CFB_SB ? BANKS(SE_ADDR_B_D[23:2]) : BANKS(SE_ADDR_A_D[23:2]);
	wire [ 1: 0] N_CFB_CAS = {SE_WRITE_A_D&~SE_ADDR_A_D[1]&PHASE1_D,SE_WRITE_A_D&SE_ADDR_A_D[1]&PHASE1_D}|{SE_WRITE_B_D&~SE_ADDR_B_D[1]&PHASE2_D,SE_WRITE_B_D&SE_ADDR_B_D[1]&PHASE2_D};
	wire [ 1: 0] N_CFB_WE = {2{N_CFB && NST_CFB_W}} & N_CFB_CAS;
	wire [ 1: 0] N_CFB_OE = {2{N_CFB && NST_CFB_R}} & N_CFB_CAS;

	//the serial port
	wire         N_LTRANS = N_SP && (PFL_D ? (NST_PREV_T || NST_PREV_S) : (NST_CURR_T || NST_CURR_S));
	wire         N_RTRANS = N_SP && (PFL_D ? (NST_CURR_T || NST_CURR_S) : (NST_PREV_T || NST_PREV_S));
	wire         N_LSPLIT = N_SP && (PFL_D ? NST_PREV_S : NST_CURR_S);
	wire         N_RSPLIT = N_SP && (PFL_D ? NST_CURR_S : NST_PREV_S);
	wire         N_CLUT   = N_SP && NST_CLUT;
	wire         N_CLRW   = N_SP && NST_CLRW;

	//The part of the signals that only changes with CE_R
	bit          M_LRAS0,M_RRAS0,M_RAS2,M_RAS3;		//RAS, without the bank of a DMA stack word
	bit          M_STK0,M_STK2,M_STK3;					//a DMA cycle at the address of the DMA stack word (bank 0: VRAM, 2, 3: DRAM)
	bit          M_LCAS,M_RCAS,M_WE,M_LOE,M_ROE,M_LDSF,M_RDSF;
	bit  [ 1: 0] M_CFB_WE,M_CFB_OE;							//the frame buffer's, with CE_R / CE_F
	bit          M_CFB_RD;
	bit          M_START,M_REF,M_LWR,M_RWR,M_LRD,M_RRD;	//CODE
	bit          M_CPU;										//the CPU's cycle
	bit  [23: 2] M_A;											//the address, when it is not:
	bit  [ 1: 0] M_A_SEL;										//1: the DMA stack word, 2: CPU_ADDR, 3: CPU_ADDR for the serial port
	always @(posedge CLK or negedge RST_N) begin
		bit  [23: 2] a;

		if (!RST_N) begin
			{M_LRAS0,M_RRAS0,M_RAS2,M_RAS3} <= '0;
			{M_STK0,M_STK2,M_STK3} <= '0;
			{M_LCAS,M_RCAS,M_WE,M_LOE,M_ROE,M_LDSF,M_RDSF} <= '0;
			{M_CFB_WE,M_CFB_OE,M_CFB_RD} <= '0;
			{M_START,M_REF,M_LWR,M_RWR,M_LRD,M_RRD} <= '0;
			M_CPU <= 1;
			M_A <= '0;
			M_A_SEL <= '0;
		end
		else if (EN && CE_R) begin
			M_LRAS0 <= (N_CFB && N_CFB_BANK[2]) || (N_AG_ANY && N_AG_BANK[2]) || N_LTRANS || N_CLUT || N_CLRW;
			M_RRAS0 <= (N_CFB && N_CFB_BANK[2]) || (N_AG_ANY && N_AG_BANK[2]) || N_RTRANS || N_CLUT || N_CLRW;
			M_RAS2  <= (N_CFB && N_CFB_BANK[0]) || (N_AG_ANY && (N_AG_BANK[0] || NST_REF) && D0_ON);
			M_RAS3  <= (N_CFB && N_CFB_BANK[1]) || (N_AG_ANY && (N_AG_BANK[1] || NST_REF) && D1_ON);
			M_STK0  <= N_AG_ANY && N_STACK;
			M_STK2  <= N_AG_ANY && N_STACK && D0_ON;
			M_STK3  <= N_AG_ANY && N_STACK && D1_ON;

			M_LCAS  <= (N_AG && NST_ACCESS && PHASE2_D) || ((N_LTRANS || N_CLRW) && PHASE2_D);
			M_RCAS  <= (N_AG && NST_ACCESS && PHASE2_D) || ((N_RTRANS || N_CLRW) && PHASE2_D);
			M_WE    <=  N_AG && NST_ACCESS &&  NST_WRITE && PHASE2_D;
			M_LOE   <= (N_AG && NST_ACCESS && !NST_WRITE && PHASE2_D) || (N_LTRANS && PHASE1_D) || (N_CLRW && PHASE2_D);
			M_ROE   <= (N_AG && NST_ACCESS && !NST_WRITE && PHASE2_D) || (N_RTRANS && PHASE1_D) || (N_CLRW && PHASE2_D);
			M_LDSF  <= N_LSPLIT && PHASE1_D;
			M_RDSF  <= N_RSPLIT && PHASE1_D;
			M_CFB_WE <= N_CFB_WE;
			M_CFB_OE <= N_CFB_OE;
			M_CFB_RD <= |N_CFB_OE;

			M_START <= (N_CFB && NST_CFB_S) || (N_AG && NST_START) || N_CLUT;
			M_REF   <= N_AG && NST_REF;
			M_LWR   <= N_CFB_WE[1] || (N_AG && NST_ACCESS &&  NST_WRITE && PHASE2_D);
			M_RWR   <= N_CFB_WE[0] || (N_AG && NST_ACCESS &&  NST_WRITE && PHASE2_D);
			M_LRD   <= N_CFB_OE[1] || (N_AG && NST_ACCESS && !NST_WRITE && PHASE1_D) || (N_CLRW && PHASE1_D);
			M_RRD   <= N_CFB_OE[0] || (N_AG && NST_ACCESS && !NST_WRITE && PHASE1_D) || (N_CLRW && PHASE1_D);

			M_CPU   <= N_CPU;

			//The address counts only with a RAS: a CPU cycle has none while it stretches (PHASE1) or is at a DMA register
			a = PHASE1_D ? ADDER_OUT : ADDR_SRC_OUT;
			M_A     <= N_CFB ? (N_CFB_AB ? SE_ADDR_B_D[23:2] : SE_ADDR_A_D[23:2]) :
			           CPU_GRANT_D && CPU_SPORT_SEL ? {4'b0000,a[10:2],9'b000000000} : a;
			M_A_SEL <= N_CFB || !PHASE1_D ? 2'd0 :
			           CPU_GRANT_D ? (!CPU_MERGE_NX ? 2'd0 : CPU_SPORT_SEL ? 2'd3 : 2'd2) :
			           DMA_ADDR_SEL_D ? 2'd1 : 2'd0;
		end
	end

	//The CPU's part: its interface changes with CE_R too, but its address and its copy CPU_ADDR also at the other clocks
	wire         X_PH1 = EN && CE_R ? PHASE1_D : PHASE1;
	wire         X_PH2 = EN && CE_R ? PHASE2_D : PHASE2;
	wire         X_CPU = EN && CE_R ? N_CPU : M_CPU;
	wire         X_ACC = X_CPU && CPU_ACCESS_NX;
	wire         X_STA = X_CPU && CPU_START_NX;
	wire         CPU_RAM_SEL = CPU_DRAM0_SEL || CPU_DRAM1_SEL || CPU_VRAM_SEL;
	wire         X_WR  = (CPU_RAM_SEL && X_PH2) || (CPU_SPORT_SEL && !CPU_ADDR_NX[13] && X_PH1);
	bit          C_RAS0,C_RAS2,C_RAS3,C_CAS,C_OE,C_DSF,C_START,C_WR,C_RD;
	bit  [ 3: 0] C_WE;
	always @(posedge CLK or negedge RST_N) begin
		if (!RST_N) begin
			{C_RAS0,C_RAS2,C_RAS3,C_CAS,C_OE,C_DSF,C_START,C_WR,C_RD} <= '0;
			C_WE <= '0;
		end
		else begin
			C_RAS0  <= ((X_STA || X_ACC) && CPU_VRAM_SEL) || (X_ACC && CPU_SPORT_SEL);
			C_RAS2  <= (X_STA || X_ACC) && CPU_DRAM0_SEL;
			C_RAS3  <= (X_STA || X_ACC) && CPU_DRAM1_SEL;
			C_CAS   <= X_ACC && (CPU_RAM_SEL || CPU_SPORT_SEL) && X_PH2;
			C_WE    <= {4{X_ACC && X_WR}} & CPU_WE_NX;
			C_OE    <= X_ACC && ((CPU_RAM_SEL && !(|CPU_WE_NX) && X_PH2) || (CPU_SPORT_SEL && !(|CPU_ADDR_NX[14:13]) && X_PH1));
			C_DSF   <= X_ACC && CPU_SPORT_SEL && |CPU_ADDR_NX[14:13];
			C_START <= X_STA;
			C_WR    <= X_ACC && CPU_RAM_SEL &&  (|CPU_WE_NX) && X_PH2;
			C_RD    <= X_ACC && CPU_RAM_SEL && !(|CPU_WE_NX) && X_PH1;
		end
	end

	//the bank of the DMA stack word (the DRAM ones count only for a bank of a size, whose end ends in 20 one bits)
	wire         STK_DRAM0 = DMA_STACK_OUT[23:20] <= DRAM0_END[23:20];
	wire         STK_DRAM1 = DMA_STACK_OUT[23:20] >= DRAM1_START[23:20] && DMA_STACK_OUT[23:20] <= DRAM1_END[23:20];
	wire         STK_VRAM  = DMA_STACK_OUT[23:20] >= VRAM_START[23:20] && (DMA_STACK_OUT[23:20] < VRAM_END[23:20] || (DMA_STACK_OUT[23:20] == VRAM_END[23:20] && DMA_STACK_OUT[19:2] == 18'd0));

	wire [23: 2] MEM_A = M_A_SEL == 2'd0 ? M_A :
	                     M_A_SEL == 2'd1 ? DMA_STACK_OUT :
	                     M_A_SEL == 2'd2 ? CPU_ADDR : {4'b0000,CPU_ADDR[10:2],9'b000000000};

	assign LA       = MEM_A;
	assign LRAS0_N  = ~(M_LRAS0 | C_RAS0 | (M_STK0 & STK_VRAM));
	assign LRAS2_N  = ~(M_RAS2  | C_RAS2 | (M_STK2 & STK_DRAM0));
	assign LRAS3_N  = ~(M_RAS3  | C_RAS3 | (M_STK3 & STK_DRAM1));
	assign LCAS_N   = ~(M_LCAS | C_CAS | (M_CFB_WE[1] & CE_R) | (M_CFB_OE[1] & CE_F));
	assign LWE_N[1] = ~(M_WE | C_WE[3] | (M_CFB_WE[1] & CE_R));
	assign LWE_N[0] = ~(M_WE | C_WE[2] | (M_CFB_WE[1] & CE_R));
	assign LOE_N    = ~(M_LOE | C_OE | (M_CFB_OE[1] & CE_F));
	assign LDSF     = M_LDSF | C_DSF;
	assign CFB_RD   = M_CFB_RD;
	assign LCODE    = {M_START|C_START,M_REF,M_LWR|C_WR,M_LRD|C_RD};

	assign RA       = MEM_A;
	assign RRAS0_N  = ~(M_RRAS0 | C_RAS0 | (M_STK0 & STK_VRAM));
	assign RRAS2_N  = LRAS2_N;
	assign RRAS3_N  = LRAS3_N;
	assign RCAS_N   = ~(M_RCAS | C_CAS | (M_CFB_WE[0] & CE_R) | (M_CFB_OE[0] & CE_F));
	assign RWE_N[1] = ~(M_WE | C_WE[1] | (M_CFB_WE[0] & CE_R));
	assign RWE_N[0] = ~(M_WE | C_WE[0] | (M_CFB_WE[0] & CE_R));
	assign ROE_N    = ~(M_ROE | C_OE | (M_CFB_OE[0] & CE_F));
	assign RDSF     = M_RDSF | C_DSF;
	assign RCODE    = {M_START|C_START,M_REF,M_RWR|C_WR,M_RRD|C_RD};
	
endmodule

