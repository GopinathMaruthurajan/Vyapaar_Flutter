String? bankLogoAsset(String bankLogoId) {
  final id = bankLogoId.trim().toUpperCase();
  final name = switch (id) {
    'AXB' || 'AXIS BANK' => 'print_axb.jpg',
    'EQB' || 'EQU' => 'print_equ.bmp',
    'WOW' => 'print_wowpe.png',
    'RBL' => 'print_rbl.png',
    _ when _bmpIds.contains(id) => 'print_${id.toLowerCase()}.bmp',
    _ => null,
  };
  return name == null ? null : 'assets/banks/$name';
}

const _bmpIds = {
  'ADCB', 'APCB', 'AUB', 'BCCB', 'BCUB', 'BMCB', 'BPL', 'CGGB', 'CRGB', 'CSBB', 'DBS', 'DCB', //
  'FDB', 'GCB', 'IBB', 'IOB', 'JCCB', 'JRGB', 'KBL', 'KCUB', 'KVB', 'MNSB', 'NRB', 'PPY', //
  'RNSB', 'SBI', 'SCB', 'SCUB', 'SGB', 'TMCC', 'UBI', 'VRK', 'WCL',
};
