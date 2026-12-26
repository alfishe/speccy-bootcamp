#!/usr/bin/env python3
"""Make lvd2's AY-3-8910 die model (rtl/ay_model.v) simulate in Icarus Verilog.

Icarus does not support trireg (charge storage) nets. This replaces each one by a plain wire with a weak bus keeper
that holds the last strong value, which is what the stored charge does on the die.

Usage: make_keeper_model.py <ay-3-8910_reverse_engineered>/rtl/ay_model.v ay_model_keep.v
Then:  iverilog -g2012 -o tb_ay tb_ay_model.v ay_model_keep.v && vvp -n tb_ay
       (+nomask skips the mask and detect part, +from=N +to=M limits the select sweep; the full sweep takes minutes)
"""
import re
import sys

KEEPER = '''
// Bus keeper standing in for a trireg net
module keeper1(inout wire n);
    reg v = 1'bx;
    assign (weak0, weak1) n = v;
    always @(n) if (n === 1'b0 || n === 1'b1) v = n;
endmodule
'''

count = 0


def replace(m):
    global count
    indent, width, names = m.group(1), m.group(2), m.group(3)
    out = []
    for name in [x.strip() for x in names.split(',')]:
        count += 1
        if width:
            g = f'g_k{count}'
            out.append(f'{indent}wire {width.strip()} {name};\n'
                       f'{indent}genvar {g}; generate for ({g} = 0; {g} < $bits({name}); {g} = {g} + 1) '
                       f'begin : k_{name}_{count} keeper1 k({name}[{g}]); end endgenerate')
        else:
            out.append(f'{indent}wire {name}; keeper1 k_{name}_{count}({name});')
    return '\n'.join(out)


src = open(sys.argv[1]).read()
src = re.sub(r'^([ \t]*)trireg\s*(\[[^\]]+\])?\s*([A-Za-z_0-9, ]+);', replace, src, flags=re.M)
open(sys.argv[2], 'w').write(src + KEEPER)
print(f'{count} trireg nets replaced')
