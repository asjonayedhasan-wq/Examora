// পর্যায় সারণী / Periodic Table (akter, ২০২৬-১২-২৪):
// রসায়ন সূত্রের ভেতরে + Home menu-র নিচে। 118 মৌল, রঙিন,
// search (প্রতীক/English/বাংলা/সংখ্যা), zoom, tap-এ বিস্তারিত।
// English নাম প্রধান, বাংলা নাম detail/search-এও আছে।
// পুরোপুরি offline — কোনো download/SQL লাগে না।

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'i18n.dart';
import 'theme.dart';

class _El {
  const _El(this.z, this.sym, this.en, this.bn, this.mass, this.group,
      this.period, this.row, this.cat);
  final int z;
  final String sym;
  final String en;
  final String bn;
  final double mass;
  final int group;
  final int period;
  final int row; // display row (9/10 = lanthanide/actinide)
  final String cat;
}

const List<_El> _elements = <_El>[
  _El(1, 'H', 'Hydrogen', 'হাইড্রোজেন', 1.008, 1, 1, 1, 'nonmetal'),
  _El(2, 'He', 'Helium', 'হিলিয়াম', 4.003, 18, 1, 1, 'noble'),
  _El(3, 'Li', 'Lithium', 'লিথিয়াম', 6.94, 1, 2, 2, 'alkali'),
  _El(4, 'Be', 'Beryllium', 'বেরিলিয়াম', 9.012, 2, 2, 2, 'alkaline'),
  _El(5, 'B', 'Boron', 'বোরন', 10.81, 13, 2, 2, 'metalloid'),
  _El(6, 'C', 'Carbon', 'কার্বন', 12.011, 14, 2, 2, 'nonmetal'),
  _El(7, 'N', 'Nitrogen', 'নাইট্রোজেন', 14.007, 15, 2, 2, 'nonmetal'),
  _El(8, 'O', 'Oxygen', 'অক্সিজেন', 15.999, 16, 2, 2, 'nonmetal'),
  _El(9, 'F', 'Fluorine', 'ফ্লোরিন', 18.998, 17, 2, 2, 'halogen'),
  _El(10, 'Ne', 'Neon', 'নিয়ন', 20.180, 18, 2, 2, 'noble'),
  _El(11, 'Na', 'Sodium', 'সোডিয়াম', 22.990, 1, 3, 3, 'alkali'),
  _El(12, 'Mg', 'Magnesium', 'ম্যাগনেসিয়াম', 24.305, 2, 3, 3, 'alkaline'),
  _El(13, 'Al', 'Aluminium', 'অ্যালুমিনিয়াম', 26.982, 13, 3, 3, 'post'),
  _El(14, 'Si', 'Silicon', 'সিলিকন', 28.085, 14, 3, 3, 'metalloid'),
  _El(15, 'P', 'Phosphorus', 'ফসফরাস', 30.974, 15, 3, 3, 'nonmetal'),
  _El(16, 'S', 'Sulfur', 'সালফার', 32.06, 16, 3, 3, 'nonmetal'),
  _El(17, 'Cl', 'Chlorine', 'ক্লোরিন', 35.45, 17, 3, 3, 'halogen'),
  _El(18, 'Ar', 'Argon', 'আর্গন', 39.948, 18, 3, 3, 'noble'),
  _El(19, 'K', 'Potassium', 'পটাশিয়াম', 39.098, 1, 4, 4, 'alkali'),
  _El(20, 'Ca', 'Calcium', 'ক্যালসিয়াম', 40.078, 2, 4, 4, 'alkaline'),
  _El(21, 'Sc', 'Scandium', 'স্ক্যান্ডিয়াম', 44.956, 3, 4, 4, 'transition'),
  _El(22, 'Ti', 'Titanium', 'টাইটানিয়াম', 47.867, 4, 4, 4, 'transition'),
  _El(23, 'V', 'Vanadium', 'ভ্যানাডিয়াম', 50.942, 5, 4, 4, 'transition'),
  _El(24, 'Cr', 'Chromium', 'ক্রোমিয়াম', 51.996, 6, 4, 4, 'transition'),
  _El(25, 'Mn', 'Manganese', 'ম্যাঙ্গানিজ', 54.938, 7, 4, 4, 'transition'),
  _El(26, 'Fe', 'Iron', 'লোহা', 55.845, 8, 4, 4, 'transition'),
  _El(27, 'Co', 'Cobalt', 'কোবাল্ট', 58.933, 9, 4, 4, 'transition'),
  _El(28, 'Ni', 'Nickel', 'নিকেল', 58.693, 10, 4, 4, 'transition'),
  _El(29, 'Cu', 'Copper', 'তামা', 63.546, 11, 4, 4, 'transition'),
  _El(30, 'Zn', 'Zinc', 'দস্তা', 65.38, 12, 4, 4, 'transition'),
  _El(31, 'Ga', 'Gallium', 'গ্যালিয়াম', 69.723, 13, 4, 4, 'post'),
  _El(32, 'Ge', 'Germanium', 'জার্মেনিয়াম', 72.630, 14, 4, 4, 'metalloid'),
  _El(33, 'As', 'Arsenic', 'আর্সেনিক', 74.922, 15, 4, 4, 'metalloid'),
  _El(34, 'Se', 'Selenium', 'সেলেনিয়াম', 78.971, 16, 4, 4, 'nonmetal'),
  _El(35, 'Br', 'Bromine', 'ব্রোমিন', 79.904, 17, 4, 4, 'halogen'),
  _El(36, 'Kr', 'Krypton', 'ক্রিপ্টন', 83.798, 18, 4, 4, 'noble'),
  _El(37, 'Rb', 'Rubidium', 'রুবিডিয়াম', 85.468, 1, 5, 5, 'alkali'),
  _El(38, 'Sr', 'Strontium', 'স্ট্রনশিয়াম', 87.62, 2, 5, 5, 'alkaline'),
  _El(39, 'Y', 'Yttrium', 'ইট্রিয়াম', 88.906, 3, 5, 5, 'transition'),
  _El(40, 'Zr', 'Zirconium', 'জিরকোনিয়াম', 91.224, 4, 5, 5, 'transition'),
  _El(41, 'Nb', 'Niobium', 'নায়োবিয়াম', 92.906, 5, 5, 5, 'transition'),
  _El(42, 'Mo', 'Molybdenum', 'মলিবডেনাম', 95.95, 6, 5, 5, 'transition'),
  _El(43, 'Tc', 'Technetium', 'টেকনেশিয়াম', 98, 7, 5, 5, 'transition'),
  _El(44, 'Ru', 'Ruthenium', 'রুথেনিয়াম', 101.07, 8, 5, 5, 'transition'),
  _El(45, 'Rh', 'Rhodium', 'রোডিয়াম', 102.91, 9, 5, 5, 'transition'),
  _El(46, 'Pd', 'Palladium', 'প্যালাডিয়াম', 106.42, 10, 5, 5, 'transition'),
  _El(47, 'Ag', 'Silver', 'রুপা', 107.87, 11, 5, 5, 'transition'),
  _El(48, 'Cd', 'Cadmium', 'ক্যাডমিয়াম', 112.41, 12, 5, 5, 'transition'),
  _El(49, 'In', 'Indium', 'ইন্ডিয়াম', 114.82, 13, 5, 5, 'post'),
  _El(50, 'Sn', 'Tin', 'টিন', 118.71, 14, 5, 5, 'post'),
  _El(51, 'Sb', 'Antimony', 'অ্যান্টিমনি', 121.76, 15, 5, 5, 'metalloid'),
  _El(52, 'Te', 'Tellurium', 'টেলুরিয়াম', 127.60, 16, 5, 5, 'metalloid'),
  _El(53, 'I', 'Iodine', 'আয়োডিন', 126.90, 17, 5, 5, 'halogen'),
  _El(54, 'Xe', 'Xenon', 'জেনন', 131.29, 18, 5, 5, 'noble'),
  _El(55, 'Cs', 'Caesium', 'সিজিয়াম', 132.91, 1, 6, 6, 'alkali'),
  _El(56, 'Ba', 'Barium', 'বেরিয়াম', 137.33, 2, 6, 6, 'alkaline'),
  _El(57, 'La', 'Lanthanum', 'ল্যান্থানাম', 138.91, 3, 6, 9, 'lanthanide'),
  _El(58, 'Ce', 'Cerium', 'সেরিয়াম', 140.12, 4, 6, 9, 'lanthanide'),
  _El(59, 'Pr', 'Praseodymium', 'প্রাসিওডিমিয়াম', 140.91, 5, 6, 9,
      'lanthanide'),
  _El(60, 'Nd', 'Neodymium', 'নিওডিমিয়াম', 144.24, 6, 6, 9, 'lanthanide'),
  _El(61, 'Pm', 'Promethium', 'প্রমিথিয়াম', 145, 7, 6, 9, 'lanthanide'),
  _El(62, 'Sm', 'Samarium', 'সামারিয়াম', 150.36, 8, 6, 9, 'lanthanide'),
  _El(63, 'Eu', 'Europium', 'ইউরোপিয়াম', 151.96, 9, 6, 9, 'lanthanide'),
  _El(64, 'Gd', 'Gadolinium', 'গ্যাডোলিনিয়াম', 157.25, 10, 6, 9, 'lanthanide'),
  _El(65, 'Tb', 'Terbium', 'টার্বিয়াম', 158.93, 11, 6, 9, 'lanthanide'),
  _El(66, 'Dy', 'Dysprosium', 'ডিসপ্রোসিয়াম', 162.50, 12, 6, 9, 'lanthanide'),
  _El(67, 'Ho', 'Holmium', 'হোলমিয়াম', 164.93, 13, 6, 9, 'lanthanide'),
  _El(68, 'Er', 'Erbium', 'আরবিয়াম', 167.26, 14, 6, 9, 'lanthanide'),
  _El(69, 'Tm', 'Thulium', 'থুলিয়াম', 168.93, 15, 6, 9, 'lanthanide'),
  _El(70, 'Yb', 'Ytterbium', 'ইটারবিয়াম', 173.05, 16, 6, 9, 'lanthanide'),
  _El(71, 'Lu', 'Lutetium', 'লুটেশিয়াম', 174.97, 17, 6, 9, 'lanthanide'),
  _El(72, 'Hf', 'Hafnium', 'হ্যাফনিয়াম', 178.49, 4, 6, 6, 'transition'),
  _El(73, 'Ta', 'Tantalum', 'ট্যান্টালাম', 180.95, 5, 6, 6, 'transition'),
  _El(74, 'W', 'Tungsten', 'টাংস্টেন', 183.84, 6, 6, 6, 'transition'),
  _El(75, 'Re', 'Rhenium', 'রেনিয়াম', 186.21, 7, 6, 6, 'transition'),
  _El(76, 'Os', 'Osmium', 'অসমিয়াম', 190.23, 8, 6, 6, 'transition'),
  _El(77, 'Ir', 'Iridium', 'ইরিডিয়াম', 192.22, 9, 6, 6, 'transition'),
  _El(78, 'Pt', 'Platinum', 'প্লাটিনাম', 195.08, 10, 6, 6, 'transition'),
  _El(79, 'Au', 'Gold', 'সোনা', 196.97, 11, 6, 6, 'transition'),
  _El(80, 'Hg', 'Mercury', 'পারদ', 200.59, 12, 6, 6, 'transition'),
  _El(81, 'Tl', 'Thallium', 'থ্যালিয়াম', 204.38, 13, 6, 6, 'post'),
  _El(82, 'Pb', 'Lead', 'সিসা', 207.2, 14, 6, 6, 'post'),
  _El(83, 'Bi', 'Bismuth', 'বিসমাথ', 208.98, 15, 6, 6, 'post'),
  _El(84, 'Po', 'Polonium', 'পোলোনিয়াম', 209, 16, 6, 6, 'metalloid'),
  _El(85, 'At', 'Astatine', 'অ্যাস্টাটিন', 210, 17, 6, 6, 'halogen'),
  _El(86, 'Rn', 'Radon', 'রেডন', 222, 18, 6, 6, 'noble'),
  _El(87, 'Fr', 'Francium', 'ফ্রান্সিয়াম', 223, 1, 7, 7, 'alkali'),
  _El(88, 'Ra', 'Radium', 'রেডিয়াম', 226, 2, 7, 7, 'alkaline'),
  _El(89, 'Ac', 'Actinium', 'অ্যাক্টিনিয়াম', 227, 3, 7, 10, 'actinide'),
  _El(90, 'Th', 'Thorium', 'থোরিয়াম', 232.04, 4, 7, 10, 'actinide'),
  _El(91, 'Pa', 'Protactinium', 'প্রোট্যাক্টিনিয়াম', 231.04, 5, 7, 10,
      'actinide'),
  _El(92, 'U', 'Uranium', 'ইউরেনিয়াম', 238.03, 6, 7, 10, 'actinide'),
  _El(93, 'Np', 'Neptunium', 'নেপচুনিয়াম', 237, 7, 7, 10, 'actinide'),
  _El(94, 'Pu', 'Plutonium', 'প্লুটোনিয়াম', 244, 8, 7, 10, 'actinide'),
  _El(95, 'Am', 'Americium', 'অ্যামেরিসিয়াম', 243, 9, 7, 10, 'actinide'),
  _El(96, 'Cm', 'Curium', 'কিউরিয়াম', 247, 10, 7, 10, 'actinide'),
  _El(97, 'Bk', 'Berkelium', 'বার্কেলিয়াম', 247, 11, 7, 10, 'actinide'),
  _El(98, 'Cf', 'Californium', 'ক্যালিফোর্নিয়াম', 251, 12, 7, 10, 'actinide'),
  _El(99, 'Es', 'Einsteinium', 'আইনস্টাইনিয়াম', 252, 13, 7, 10, 'actinide'),
  _El(100, 'Fm', 'Fermium', 'ফার্মিয়াম', 257, 14, 7, 10, 'actinide'),
  _El(101, 'Md', 'Mendelevium', 'মেন্ডেলেভিয়াম', 258, 15, 7, 10, 'actinide'),
  _El(102, 'No', 'Nobelium', 'নোবেলিয়াম', 259, 16, 7, 10, 'actinide'),
  _El(103, 'Lr', 'Lawrencium', 'লরেনসিয়াম', 266, 17, 7, 10, 'actinide'),
  _El(104, 'Rf', 'Rutherfordium', 'রাদারফোর্ডিয়াম', 267, 4, 7, 7,
      'transition'),
  _El(105, 'Db', 'Dubnium', 'ডুবনিয়াম', 268, 5, 7, 7, 'transition'),
  _El(106, 'Sg', 'Seaborgium', 'সিবোর্গিয়াম', 269, 6, 7, 7, 'transition'),
  _El(107, 'Bh', 'Bohrium', 'বোহরিয়াম', 270, 7, 7, 7, 'transition'),
  _El(108, 'Hs', 'Hassium', 'হ্যাসিয়াম', 277, 8, 7, 7, 'transition'),
  _El(109, 'Mt', 'Meitnerium', 'মাইটনেরিয়াম', 278, 9, 7, 7, 'transition'),
  _El(110, 'Ds', 'Darmstadtium', 'ডার্মস্টাডটিয়াম', 281, 10, 7, 7,
      'transition'),
  _El(111, 'Rg', 'Roentgenium', 'রন্টজেনিয়াম', 282, 11, 7, 7, 'transition'),
  _El(112, 'Cn', 'Copernicium', 'কোপার্নিসিয়াম', 285, 12, 7, 7, 'transition'),
  _El(113, 'Nh', 'Nihonium', 'নিহোনিয়াম', 286, 13, 7, 7, 'post'),
  _El(114, 'Fl', 'Flerovium', 'ফ্লেরোভিয়াম', 289, 14, 7, 7, 'post'),
  _El(115, 'Mc', 'Moscovium', 'মস্কোভিয়াম', 290, 15, 7, 7, 'post'),
  _El(116, 'Lv', 'Livermorium', 'লিভারমোরিয়াম', 293, 16, 7, 7, 'post'),
  _El(117, 'Ts', 'Tennessine', 'টেনেসিন', 294, 17, 7, 7, 'halogen'),
  _El(118, 'Og', 'Oganesson', 'ওগানেসন', 294, 18, 7, 7, 'noble'),
];

int get periodicElementCount => _elements.length;

bool isChemistrySubject(String subject) =>
    subject.contains('রসায়ন') || subject.toLowerCase().contains('chem');

// Candy Bright (akter preview 4 confirm): pastel candy, dark ink text.
const Map<String, Color> _catColors = <String, Color>{
  'alkali': Color(0xFFFF8FAB),
  'alkaline': Color(0xFFFFB26B),
  'transition': Color(0xFFFFD93D),
  'post': Color(0xFF8CE99A),
  'metalloid': Color(0xFF63E6BE),
  'nonmetal': Color(0xFF74C0FC),
  'halogen': Color(0xFFB197FC),
  'noble': Color(0xFFDA77F2),
  'lanthanide': Color(0xFFFAA2C1),
  'actinide': Color(0xFFFFA8A8),
};
const Color _candyInk = Color(0xFF2B2D42);

/// Category নাম দুই ভাষাতেই: legend box-এ ওপরে English,
/// নিচে বাংলা (akter, ২০২৬-১২-২৪) — app-এর ভাষা যাই হোক।
(String, String) _catNames(String cat) => switch (cat) {
      'alkali' => ('Alkali metals', 'ক্ষার ধাতু'),
      'alkaline' => ('Alkaline earth metals', 'মৃৎক্ষার ধাতু'),
      'transition' => ('Transition metals', 'অবস্থান্তর ধাতু'),
      'post' => ('Post-transition metals', 'অবস্থান্তর-পরবর্তী ধাতু'),
      'metalloid' => ('Metalloids', 'অপধাতু'),
      'nonmetal' => ('Non-metals', 'অধাতু'),
      'halogen' => ('Halogens', 'হ্যালোজেন'),
      'noble' => ('Noble gases', 'নিষ্ক্রিয় গ্যাস'),
      'lanthanide' => ('Lanthanides', 'ল্যান্থানাইড'),
      _ => ('Actinides', 'অ্যাক্টিনাইড'),
    };

String _catLabel(String cat) => isEn ? _catNames(cat).$1 : _catNames(cat).$2;

/// Home menu-র নিচে + রসায়ন সূত্রের ভেতরে সুন্দর entry card।
class PeriodicTableCard extends StatelessWidget {
  const PeriodicTableCard({super.key});

  @override
  Widget build(BuildContext context) {
    const List<String> mini = <String>['H', 'He', 'Li', 'C', 'O', 'Fe', 'Au'];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const PeriodicTableScreen())),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: <Color>[
              kPrimary.withValues(alpha: 0.14),
              kAmber.withValues(alpha: 0.16),
            ]),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: kBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(tr('পর্যায় সারণী', 'Periodic Table'),
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: kInk)),
                      const SizedBox(height: 3),
                      Text(
                          tr('১১৮টি মৌল · রঙিন সারণী, search ও বিস্তারিত',
                              '118 elements · colourful table, search & details'),
                          style: TextStyle(fontSize: 13, color: kMuted)),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 5,
                        children: <Widget>[
                          for (int i = 0; i < mini.length; i++)
                            Container(
                              width: 34,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _catColors.values
                                    .elementAt(i % _catColors.length)
                                    .withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(mini[i],
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: _candyInk)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: kMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PeriodicTableScreen extends StatefulWidget {
  const PeriodicTableScreen({super.key});
  @override
  State<PeriodicTableScreen> createState() => _PeriodicTableScreenState();
}

class _PeriodicTableScreenState extends State<PeriodicTableScreen> {
  String _q = '';
  String? _cat;
  // null = পুরো সারণী screen-এ fit (সব মৌল একসঙ্গে দেখা
  // যায়); zoom বাটনে manual আকার (akter, ২০২৬-১২-২৪)।
  double? _cellManual;
  double _cell = 56;
  bool _landscape = false;

  @override
  void dispose() {
    // Screen ছাড়লেই orientation আগের মতো সবদিকে।
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  Future<void> _toggleRotate() async {
    _landscape = !_landscape;
    await SystemChrome.setPreferredOrientations(_landscape
        ? <DeviceOrientation>[
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]
        : <DeviceOrientation>[DeviceOrientation.portraitUp]);
    if (mounted) setState(() {});
  }

  // Perf: 118 মৌলের জন্য প্রতি build-এ map/query-lowercase আবার নয়।
  static final Map<String, _El> _byPos = <String, _El>{
    for (final _El e in _elements) '${e.row}-${e.group}': e,
  };
  String get _qLower => _q.toLowerCase();

  bool _match(_El e, String q) {
    if (_cat != null && e.cat != _cat) return false;
    if (q.isEmpty) return true;
    return e.sym.toLowerCase() == q ||
        e.en.toLowerCase().contains(q) ||
        e.bn.contains(_q) ||
        '${e.z}' == q;
  }

  void _detail(_El e) {
    final Color c = _catColors[e.cat]!;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(children: <Widget>[
              Container(
                width: 72,
                height: 72,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(16)),
                child: Text(e.sym,
                    style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: _candyInk)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(e.en,
                        style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                            color: kInk)),
                    Text(e.bn, style: TextStyle(fontSize: 16, color: kMuted)),
                    Text(_catLabel(e.cat),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: c)),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 14),
            _row(tr('পারমাণবিক সংখ্যা', 'Atomic number'), numStr(e.z)),
            _row(tr('পারমাণবিক ভর', 'Atomic mass'), '${e.mass}'),
            _row(tr('গ্রুপ', 'Group'), numStr(e.group)),
            _row(tr('পর্যায়', 'Period'), numStr(e.period)),
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: <Widget>[
          Expanded(child: Text(k, style: TextStyle(color: kMuted))),
          Text(v, style: TextStyle(fontWeight: FontWeight.w900, color: kInk)),
        ]),
      );

  Widget _cellWidget(_El e, String q) {
    final bool ok = _match(e, q);
    final Color c = _catColors[e.cat]!;
    return Opacity(
      opacity: ok ? 1 : 0.18,
      child: Container(
          width: _cell - 4,
          height: _cell - 4,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text('${e.z}',
                  style: TextStyle(
                      fontSize: _cell * 0.19,
                      height: 1,
                      color: _candyInk.withValues(alpha: 0.75))),
              Text(e.sym,
                  style: TextStyle(
                      fontSize: _cell * 0.34,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                      color: _candyInk)),
              if (_cell >= 58)
                Text(e.en,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: _cell * 0.16, height: 1, color: _candyInk)),
            ],
          ),
        ),
    );
  }

  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final Map<String, _El> byPos = _byPos;
    final String q = _qLower;
    // পুরো সারণী fit: ১৮ column × ৯ row screen-এর ভেতরে।
    // Landscape-এ search/legend লুকিয়ে থাকে বলে জায়গা বেশি।
    final Size size = MediaQuery.sizeOf(context);
    final double chromeH = _landscape ? 56 : 56 + 58 + 58;
    final double fitCell = ((size.width - 24) / 18)
        .clamp(12.0, 88.0)
        .clamp(12.0, ((size.height - chromeH - 24) / 9).clamp(12.0, 88.0));
    _cell = (_cellManual ?? fitCell).clamp(fitCell, 88.0);
    final Widget table = Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final int row in <int>[1, 2, 3, 4, 5, 6, 7, 9, 10])
            Row(
              children: <Widget>[
                for (int g = 1; g <= 18; g++)
                  if (byPos['$row-$g'] != null)
                    _cellWidget(byPos['$row-$g']!, q)
                  else if ((row == 6 && g == 3) || (row == 7 && g == 3))
                    Container(
                      width: _cell - 4,
                      height: _cell - 4,
                      margin: const EdgeInsets.all(2),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (row == 6
                                ? _catColors['lanthanide']!
                                : _catColors['actinide']!)
                            .withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(row == 6 ? '57–71' : '89–103',
                          style: TextStyle(
                              fontSize: _cell * 0.2,
                              fontWeight: FontWeight.w900,
                              color: kInk)),
                    )
                  else
                    SizedBox(width: _cell, height: _cell),
              ],
            ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(tr('পর্যায় সারণী', 'Periodic Table')),
        actions: <Widget>[
          IconButton(
              tooltip: tr('ছোট করো', 'Zoom out'),
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => setState(() {
                    final double next = _cell - 8;
                    _cellManual = next <= fitCell ? null : next;
                  })),
          IconButton(
              tooltip: tr('বড় করো', 'Zoom in'),
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => setState(
                  () => _cellManual = (_cell + 8).clamp(fitCell, 88.0))),
          IconButton(
              tooltip: _landscape
                  ? tr('Portrait করো', 'Back to portrait')
                  : tr('Landscape করো', 'Rotate to landscape'),
              icon: Icon(_landscape
                  ? Icons.stay_current_portrait_outlined
                  : Icons.screen_rotation_outlined),
              onPressed: _toggleRotate),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (!_landscape)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: TextField(
                onChanged: (String v) => setState(() => _q = v.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: tr(
                      'খোঁজো: Fe, Iron, লোহা বা 26', 'Search: Fe, Iron or 26'),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16)),
                  isDense: true,
                ),
              ),
            ),
          if (!_landscape)
            // Legend/category box: ওপরে English নাম, নিচে বাংলা
            // নাম একই box-এ; tap করলে ওই category highlight,
            // আবার tap করলে সব ফিরে আসে (আগের মতোই)।
            SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: <Widget>[
                  for (final String cat in _catColors.keys)
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () =>
                            setState(() => _cat = _cat == cat ? null : cat),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _catColors[cat]!.withValues(
                                alpha:
                                    _cat == null || _cat == cat ? 0.95 : 0.35),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  _cat == cat ? _candyInk : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(_catNames(cat).$1,
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      height: 1.15,
                                      fontWeight: FontWeight.w900,
                                      color: _candyInk)),
                              Text(_catNames(cat).$2,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      color: _candyInk.withValues(alpha: 0.8))),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (!_landscape)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Row(children: <Widget>[
                Expanded(child: ChoiceChip(
                  label: Text(tr('পর্যায় সারণী দেখা','View table')),
                  selected: _tab == 0,
                  onSelected: (_) => setState(() => _tab = 0))),
                const SizedBox(width: 8),
                Expanded(child: ChoiceChip(
                  label: Text(tr('মৌল দেখা','View elements')),
                  selected: _tab == 1,
                  onSelected: (_) => setState(() => _tab = 1))),
              ]),
            ),
          Expanded(
            flex: _tab == 1 && !_landscape ? 1 : 0,
            child: _tab == 1 && !_landscape
                ? ListView.builder(
                    itemCount: _elements.where((e) => _match(e, q)).length,
                    itemBuilder: (BuildContext ctx, int i) {
                      final _El e = _elements.where((e) => _match(e, q)).elementAt(i);
                      return ListTile(
                        leading: Container(width: 48, height: 48, alignment: Alignment.center,
                          decoration: BoxDecoration(color: _catColors[e.cat], borderRadius: BorderRadius.circular(2)),
                          child: Text(e.sym, style: const TextStyle(fontWeight: FontWeight.w900, color: _candyInk))),
                        title: Text('${numStr(e.z)}. ${e.en} · ${e.bn}'),
                        subtitle: Text(_catLabel(e.cat)),
                        onTap: () => _detail(e),
                      );
                    },
                  )
                : const SizedBox.shrink(),
          ),
          if (_tab == 0 || _landscape)
          Expanded(
            // Mobile: pinch zoom + pan (akter, ২০২৬-১২-২৫)।
            // Web: mouse wheel = up/down scroll, zoom নয় —
            // scrollview-ই থাকে, zoom +/- বাটনে।
            child: kIsWeb
                ? SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: table,
                    ),
                  )
                : InteractiveViewer(
                    constrained: false,
                    minScale: 0.8,
                    maxScale: 6,
                    scaleEnabled: true,
                    panEnabled: true,
                    boundaryMargin: const EdgeInsets.all(80),
                    child: table,
                  ),
          ),
        ],
      ),
    );
  }
}
