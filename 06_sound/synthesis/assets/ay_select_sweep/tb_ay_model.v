// Register select sweep on the AY-3-8910 die model (lvd2/ay-3-8910_reverse_engineered, rtl/ay_model.v).
// ZX Spectrum 128 wiring: BC2 = 1, A8 = 1, /A9 = 0; select = BDIR 1 BC1 1, write = BDIR 1 BC1 0, read = BDIR 0 BC1 1.
// Output lines (parsed by the report script):
//   MASK r v            value read back after writing #FF to register r
//   DETECT v            the owner's detect routine: select 1, write #05, read
//   SEL s rd=XX hit=..  for select value s: what a read returns right after it ('ZZ' = nobody drives the bus),
//                       and which registers a following data write of #5A changed (none / list)
`timescale 1ns/1ps
module tb;
    reg clk = 0;
    always #285 clk = ~clk;               // ~1.75 MHz
    reg _rst = 0;
    reg bdir = 0, bc1 = 0;
    wire bc2 = 1'b1;
    reg [7:0] dout = 8'h00;
    reg drive = 0;
    wire [7:0] da;
    assign da = drive ? dout : 8'hzz;
    tri1 [7:0] ioa, iob;                  // the chip's pull-ups (not in the model)
    wire [3:0] cha, chb, chc;
    wire test1;

    ay_model dut(.clk(clk), ._rst(_rst), .da(da), .bdir(bdir), .bc2(bc2), .bc1(bc1), .a8(1'b1), ._a9(1'b0),
                 .ioa(ioa), .iob(iob), .test1(test1), .test2(1'b0), .ch_a(cha), .ch_b(chb), .ch_c(chc));

    task idle; begin bdir = 0; bc1 = 0; #600; end endtask
    task sel(input [7:0] r); begin dout = r; drive = 1; #200; bdir = 1; bc1 = 1; #600; bdir = 0; bc1 = 0; #200; drive = 0; #600; end endtask
    task wr(input [7:0] v); begin dout = v; drive = 1; #200; bdir = 1; bc1 = 0; #600; bdir = 0; #200; drive = 0; #600; end endtask
    task rd(output [7:0] v); begin drive = 0; #200; bdir = 0; bc1 = 1; #600; v = da; bc1 = 0; #600; end endtask

    function [15:0] hex2(input [7:0] v);  // two hex digits, ZZ for a floating bus
        hex2 = (v === 8'hzz) ? "ZZ" : {hd(v[7:4]), hd(v[3:0])};
    endfunction
    function [7:0] hd(input [3:0] n); hd = (n === 4'bxxxx || n === 4'bzzzz) ? "?" : (n < 10 ? "0" + n : "A" + n - 10); endfunction

    reg [7:0] v;
    reg [7:0] pre [0:15];
    reg [7:0] post [0:15];
    integer s, r, n, from, to;
    initial begin
        #2000 _rst = 1; #2000;
        // unused bits: write #FF, read back
        if (!$test$plusargs("nomask")) begin
            for (r = 0; r < 16; r = r + 1) begin sel(r); wr(8'hFF); sel(r); rd(v); $display("MASK %0d %s", r, hex2(v)); end
            // the detect routine
            _rst = 0; #2000 _rst = 1; #2000;
            sel(8'd1); wr(8'h05); rd(v); $display("DETECT %s", hex2(v));
        end
        if (!$value$plusargs("from=%d", from)) from = 0;
        if (!$value$plusargs("to=%d", to)) to = 256;
        for (s = from; s < to; s = s + 1) begin
            _rst = 0; #2000 _rst = 1; #2000;
            for (r = 0; r < 16; r = r + 1) begin sel(r); wr(8'h00); end
            sel(8'd7); wr(8'hC0);          // ports as outputs: R14 / R15 read their latches
            for (r = 0; r < 16; r = r + 1) pre[r] = (r == 7) ? 8'hC0 : 8'h00;   // known: reset, then R7 = #C0
            sel(8'd3);                     // a valid selection first: R3
            sel(s[7:0]); rd(v);
            wr(8'h5A);
            $write("SEL %0d rd=%s hit=", s, hex2(v));
            n = 0;
            for (r = 0; r < 16; r = r + 1) begin sel(r); rd(post[r]); if (post[r] !== pre[r]) begin $write("R%0d:%s ", r, hex2(post[r])); n = n + 1; end end
            if (n == 0) $write("none");
            $display("");
        end
        $finish;
    end
endmodule
