"""download the official, unmodified urbana ddr example into build/vendor."""
from pathlib import Path
import hashlib
import urllib.request

URL = 'https://www.realdigital.org/downloads/45eb12d2b629dc443b954667cae7b9b3.txt'


def main():
    out = Path(__file__).resolve().parent/'build'/'vendor'
    out.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(URL, timeout=30) as response:
        data = response.read()
    if b'proc write_mig_file_bd_mig_7series_0_0' not in data:
        raise RuntimeError('unexpected vendor response')
    (out/'UrbanaDDRtest.tcl').write_bytes(data)
    (out/'source.txt').write_text(f'{URL}\nsha256={hashlib.sha256(data).hexdigest()}\n')
    constraints = out/'constraints'
    constraints.mkdir(exist_ok=True)
    # these port names come from the official example; pins come from the board xdc.
    (constraints/'bd-mem.xdc').write_text('''create_clock -period 10.000 [get_ports clk_100mhz]
set_property -dict {PACKAGE_PIN N15 IOSTANDARD LVCMOS33} [get_ports clk_100mhz]
set_property -dict {PACKAGE_PIN J2 IOSTANDARD LVCMOS25} [get_ports sys_rst]
set_property -dict {PACKAGE_PIN B16 IOSTANDARD LVCMOS33} [get_ports uart_txd]
set_property -dict {PACKAGE_PIN A16 IOSTANDARD LVCMOS33} [get_ports uart_rxd]
set_property -dict {PACKAGE_PIN C13 IOSTANDARD LVCMOS33} [get_ports init_calib_complete]
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
''')
    print(f'downloaded official example to {out}; source hash recorded')


if __name__ == '__main__':
    main()
