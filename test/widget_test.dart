import 'package:flutter_test/flutter_test.dart';

// OddCam 相机应用的占位测试
// 相机功能需要真机 / 模拟器才能验证，这里只做最基础的 import 检查
void main() {
  test('项目依赖能正常加载', () {
    // 如果依赖有问题，这里在编译阶段就会报错
    expect(true, isTrue);
  });
}
