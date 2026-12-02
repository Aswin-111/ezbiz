// Bill JSON shaped like the server's POST /bills and GET /bills/:id
// responses (billService.js), passed through jsonEncode → jsonDecode so the
// int/double mix matches production.
import 'dart:convert';

dynamic _wire(Object o) => jsonDecode(jsonEncode(o));

const _company = {
  'name': 'Shop One',
  'address_one': '12 Market Road',
  'address_two': 'Pune',
  'phone': '9800000000',
  'gstin': '27AAPFU0939F1ZV',
  'state_code': '27',
  'state_name': 'Maharashtra',
  'bank_name': 'SBI',
  'bank_acc_no': '1234567890',
  'bank_ifsc': 'SBIN0000001',
  'upi_id': 'shop@upi',
  'terms': 'Goods once sold will not be taken back.',
};

List<Map<String, dynamic>> billItems() => (_wire([
      {
        'line_no': 1, 'item_code': 'I1', 'item_name': 'Hair Serum 25ML', 'item_qty': 2, 'item_free': 1,
        'item_price': 100, 'item_netrate': 118, 'item_tax': 18, 'item_disc': 0, 'hsn_code': '3305',
        'taxable': 200, 'tax_amount': 36, 'trx_total': 236,
      },
      {
        'line_no': 2, 'item_code': 'I2', 'item_name': '1 1/2 MTR TUBE', 'item_qty': 1.5, 'item_free': 0,
        'item_price': 12.5, 'item_netrate': 13.13, 'item_tax': 5, 'item_disc': 10, 'hsn_code': '',
        'taxable': 16.88, 'tax_amount': 0.84, 'trx_total': 17.72,
      },
    ]) as List)
        .cast<Map<String, dynamic>>();

Map<String, dynamic> billR({bool igst = false}) => _wire({
      'bill_no': 'S-001/26-27', 'bill_seq': 1, 'fin_year': '26-27', 'bill_date': '2026-12-02', 'bill_time': '11:05:42',
      'status': 'N', 'gst_type': 'R', 'company': _company,
      'customer': {
        'code': '1001', 'name': 'Apollo Stores', 'address': 'Main Street', 'gstin': igst ? '29AAGCB7383J1Z4' : '',
        'state_code': igst ? '29' : '27', 'state_name': igst ? 'Karnataka' : 'Maharashtra',
      },
      'place_of_supply': igst ? {'code': '29', 'name': 'Karnataka'} : {'code': '27', 'name': 'Maharashtra'},
      'inter_state': igst,
      'tax_summary': {
        'kind': igst ? 'IGST' : 'CGST_SGST',
        'rates': [
          igst
              ? {'rate': 5, 'taxable_paise': 1688, 'tax_paise': 84, 'igst_paise': 84, 'taxable': 16.88, 'tax': 0.84, 'igst': 0.84}
              : {'rate': 5, 'taxable_paise': 1688, 'tax_paise': 84, 'sgst_paise': 42, 'cgst_paise': 42, 'taxable': 16.88, 'tax': 0.84, 'sgst': 0.42, 'cgst': 0.42},
          igst
              ? {'rate': 18, 'taxable_paise': 20000, 'tax_paise': 3600, 'igst_paise': 3600, 'taxable': 200, 'tax': 36, 'igst': 36}
              : {'rate': 18, 'taxable_paise': 20000, 'tax_paise': 3601, 'sgst_paise': 1800, 'cgst_paise': 1801, 'taxable': 200, 'tax': 36.01, 'sgst': 18, 'cgst': 18.01},
        ],
      },
      'trx_total': 253.72, 'total_paise': 25372, 'taxable_paise': 21688, 'tax_paise': 3684, 'trx_disc': 1.88,
      'amount_in_words': 'Rupees Two Hundred Fifty Three and Seventy Two Paise Only',
      'pay_mode': 'UPI', 'amount_received': 100, 'balance_before': 500, 'balance_after': 653.72,
    }) as Map<String, dynamic>;

Map<String, dynamic> billC() => {
      ...billR(),
      'bill_no': 'C-07/26-27',
      'gst_type': 'C',
      'tax_summary': _wire({'kind': 'NONE', 'rates': [], 'tax_paise': 0, 'taxable_paise': 25372}),
      'tax_paise': 0,
    };

Map<String, dynamic> billN() => {
      ...billR(),
      'bill_no': '7/26-27',
      'gst_type': 'N',
      'company': {..._company, 'gstin': ''},
      'tax_summary': _wire({'kind': 'NONE', 'rates': [], 'tax_paise': 0, 'taxable_paise': 25372}),
      'tax_paise': 0,
      'pay_mode': 'CREDIT',
      'amount_received': 0,
      'balance_after': 753.72,
    };
