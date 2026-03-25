import 'dart:ffi';

@Native<Int Function(Int, Int)>(symbol: 'add')
external int add(int a, int b);
