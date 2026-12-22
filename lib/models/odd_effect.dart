// Order is shared with convolution.frag.
enum OddEffect {
  off('关闭'),
  binary('二值化'),
  emboss('浮雕'),
  edges('电光轮廓'),
  thermal('异星热像'),
  dots('漫画网点'),
  contour('等高线'),
  prism('棱镜谱'),
  kaleido('万花筒'),
  bubble('鱼眼泡'),
  tiles('复眼'),
  blinds('碎玻璃'),
  rings('水波洞'),
  slit('裂隙'),
  matrix('点阵屏'),
  woodcut('木刻');

  const OddEffect(this.label);
  final String label;
  bool get remap => index >= kaleido.index && index <= slit.index;
  bool get spatial => this == emboss || this == edges;
}
