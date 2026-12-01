import 'dart:convert';

import 'package:ezbiz/helper/num_parse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('asDouble/asInt accept what jsonDecode and old syncs produce', () {
    final row = jsonDecode('{"a":80,"b":12.5,"c":"12.50","d":"","e":null,"f":"x","g":-6,"h":2.5}');
    expect(asDouble(row['a']), 80.0);
    expect(asDouble(row['b']), 12.5);
    expect(asDouble(row['c']), 12.5);
    expect(asDouble(row['d']), 0);
    expect(asDouble(row['e']), 0);
    expect(asDouble(row['f'], fallback: 1), 1);
    expect(asInt(row['b']), 12);
    expect(asInt(row['c']), 12);
    expect(asInt(row['g']), -6);
    expect(asInt(row['f'], fallback: 7), 7);
    expect(asDouble(double.nan), 0);
  });

  test('display helpers', () {
    expect(qtyText(25), '25');
    expect(qtyText(25.0), '25');
    expect(qtyText(2.5), '2.5');
    expect(qtyText(-6), '-6');
    expect(qtyText('1.250'), '1.25');
    expect(asText(null, fallback: '—'), '—');
    expect(asText(123), '123');
    expect(initialOf(''), '?');
    expect(initialOf(' shop'), 'S');
    expect(initialOf(null), '?');
  });
}
