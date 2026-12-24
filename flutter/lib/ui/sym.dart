// The app's symbols: Windows' own Fluent icons there, Material icons on Android.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

const _fluent = 'Segoe Fluent Icons';

/// Windows 10 has the same symbols under another name.
const _older = ['Segoe MDL2 Assets'];

abstract final class Sym {
  static bool get _windows => defaultTargetPlatform == TargetPlatform.windows;
  static IconData get check =>
      _windows ? const IconData(0xe73e, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.check;
  static IconData get checkCircle =>
      _windows ? const IconData(0xe930, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.check_circle_outline;
  static IconData get circle =>
      _windows ? const IconData(0xea3a, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.circle_outlined;
  static IconData get close =>
      _windows ? const IconData(0xe711, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.close;
  static IconData get back =>
      _windows ? const IconData(0xe72b, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.arrow_back;
  static IconData get forward =>
      _windows ? const IconData(0xe76c, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.chevron_right;
  static IconData get left =>
      _windows ? const IconData(0xe76b, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.chevron_left;
  static IconData get down =>
      _windows ? const IconData(0xe70d, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.expand_more;
  static IconData get up =>
      _windows ? const IconData(0xe70e, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.expand_less;
  static IconData get search =>
      _windows ? const IconData(0xe721, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.search;
  static IconData get filter =>
      _windows ? const IconData(0xe71c, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.filter_list;
  static IconData get add =>
      _windows ? const IconData(0xe710, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.add;
  static IconData get minus =>
      _windows ? const IconData(0xe738, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.remove;
  static IconData get more =>
      _windows ? const IconData(0xe712, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.more_horiz;
  static IconData get list =>
      _windows ? const IconData(0xe8fd, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.list;
  static IconData get grid =>
      _windows ? const IconData(0xf0e2, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.grid_view;
  static IconData get boxes =>
      _windows ? const IconData(0xe7b8, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.inventory_2_outlined;
  static IconData get settings =>
      _windows ? const IconData(0xe713, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.settings_outlined;
  static IconData get delete =>
      _windows ? const IconData(0xe74d, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.delete_outline;
  static IconData get share =>
      _windows ? const IconData(0xe72d, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.ios_share;
  static IconData get lock =>
      _windows ? const IconData(0xe72e, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.lock_outline;
  static IconData get pin =>
      _windows ? const IconData(0xe718, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.push_pin_outlined;
  static IconData get unpin =>
      _windows ? const IconData(0xe77a, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.push_pin;
  static IconData get star =>
      _windows ? const IconData(0xe734, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.star_outline;
  static IconData get starFill =>
      _windows ? const IconData(0xe735, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.star;
  static IconData get play =>
      _windows ? const IconData(0xe768, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.play_arrow;
  static IconData get pause =>
      _windows ? const IconData(0xe769, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.pause;
  static IconData get timer =>
      _windows ? const IconData(0xe916, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.timer_outlined;
  static IconData get undo =>
      _windows ? const IconData(0xe7a7, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.undo;
  static IconData get calendar =>
      _windows ? const IconData(0xe787, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.calendar_month;
  static IconData get book =>
      _windows ? const IconData(0xe82d, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.menu_book;
  static IconData get chart =>
      _windows ? const IconData(0xe9d2, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.bar_chart;
  static IconData get scope =>
      _windows ? const IconData(0xf272, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.track_changes;
  static IconData get sparkles =>
      _windows ? const IconData(0xf4a5, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.auto_awesome;
  static IconData get edit =>
      _windows ? const IconData(0xe70f, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.edit;
  static IconData get copy =>
      _windows ? const IconData(0xe8c8, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.copy;
  static IconData get paste =>
      _windows ? const IconData(0xe77f, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.content_paste;
  static IconData get download =>
      _windows ? const IconData(0xe896, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.download;
  static IconData get upload =>
      _windows ? const IconData(0xe898, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.upload;
  static IconData get openFile =>
      _windows ? const IconData(0xe8e5, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.file_open_outlined;
  static IconData get save =>
      _windows ? const IconData(0xe74e, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.save_alt;
  static IconData get warning =>
      _windows ? const IconData(0xe7ba, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.warning_amber;
  static IconData get info =>
      _windows ? const IconData(0xe946, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.info_outline;
  static IconData get calculator =>
      _windows ? const IconData(0xe8ef, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.calculate_outlined;
  static IconData get sync =>
      _windows ? const IconData(0xe895, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.sync;
  static IconData get swap =>
      _windows ? const IconData(0xe8ab, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.sync_alt;
  static IconData get sort =>
      _windows ? const IconData(0xe8cb, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.swap_vert;
  static IconData get place =>
      _windows ? const IconData(0xe707, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.place_outlined;
  static IconData get layers =>
      _windows ? const IconData(0xe81e, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.layers_outlined;
  static IconData get flag =>
      _windows ? const IconData(0xe7c1, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.flag_outlined;
  static IconData get window =>
      _windows ? const IconData(0xe8a7, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.open_in_new;
  static IconData get game => _windows
      ? const IconData(0xe7fc, fontFamily: _fluent, fontFamilyFallback: _older)
      : Icons.sports_esports_outlined;
  static IconData get palette =>
      _windows ? const IconData(0xe790, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.palette_outlined;
  static IconData get phone =>
      _windows ? const IconData(0xe8ea, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.smartphone;
  static IconData get pc =>
      _windows ? const IconData(0xe977, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.computer;
  static IconData get network =>
      _windows ? const IconData(0xe968, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.lan_outlined;
  static IconData get tools =>
      _windows ? const IconData(0xe90f, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.build_outlined;
  static IconData get page =>
      _windows ? const IconData(0xe7c3, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.description_outlined;
  static IconData get bolt =>
      _windows ? const IconData(0xe945, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.bolt;
  static IconData get clock =>
      _windows ? const IconData(0xe823, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.schedule;
  static IconData get history =>
      _windows ? const IconData(0xe81c, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.history;
  static IconData get tag =>
      _windows ? const IconData(0xe8ec, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.sell_outlined;
  static IconData get globe =>
      _windows ? const IconData(0xe12b, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.public;
  static IconData get link =>
      _windows ? const IconData(0xe71b, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.link;
  static IconData get heart =>
      _windows ? const IconData(0xeb51, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.favorite_outline;
  static IconData get eye =>
      _windows ? const IconData(0xe7b3, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.visibility_outlined;
  static IconData get pictures =>
      _windows ? const IconData(0xe8b9, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.photo_library_outlined;
  static IconData get image =>
      _windows ? const IconData(0xe8b9, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.image_outlined;
  static IconData get sun =>
      _windows ? const IconData(0xe706, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.wb_sunny_outlined;
  static IconData get unknown =>
      _windows ? const IconData(0xe9ce, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.help_outline;
  static IconData get checklist =>
      _windows ? const IconData(0xeadf, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.checklist;
  static IconData get text =>
      _windows ? const IconData(0xe8d2, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.text_fields;
  static IconData get events =>
      _windows ? const IconData(0xe787, fontFamily: _fluent, fontFamilyFallback: _older) : Icons.event;
}
