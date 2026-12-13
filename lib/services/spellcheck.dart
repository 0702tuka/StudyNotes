/// English spell checking with a built-in dictionary of common
/// junior/senior-high-school vocabulary (2802 words), plus
/// case-conversion helpers. Pure Dart.
enum CaseStyle { lower, upper, capitalized, title, sentence, toggle }

class SpellIssue {
  const SpellIssue({
    required this.word,
    required this.offset,
    required this.suggestions,
  });
  final String word;
  final int offset;
  final List<String> suggestions;
}

class SpellCheck {
  SpellCheck._();

  static const _wordsText =
      'a abandon ability able about above abroad absence absent absolute absorb abstract absurd abuse '
      'accept access accident accompany accomplish according account accuse achieve acid acknowledge '
      'acquire across act action active activity actor actress actual actually adapt add addition '
      'additional address adequate adjust administration admire admit adopt adult advance advantage '
      'adventure advertise advice advise affair affect afford afraid after afternoon again against age '
      'agency agenda agent ago agree agreement agriculture ahead aid aim air airport alarm album alcohol '
      'alert alike alive all alley allow ally almost alone along aloud alphabet already also alter '
      'alternative although always amateur amazing ambition among amount amuse an analysis ancestor ancient '
      'and anger angle angry animal announce annual another answer anticipate anxiety anxious any apart '
      'apartment apologize apparent appeal appear appearance apple application apply appoint appointment '
      'appreciate approach appropriate approval approve april architect are area argue argument arise arm '
      'armed armor army around arrange arrest arrival arrive arrow art article artificial artist as ashamed '
      'aside ask asleep aspect assess asset assign assist associate assume assure at athlete atmosphere '
      'attach attack attempt attend attention attitude attract audience august aunt author automatic autumn '
      'available avenue average avoid awake award aware away awful awkward baby back background backward '
      'bad bag balance ball ban banana band bank bar bare bargain barn barrier base bash basic basin basis '
      'basket bath bathroom battle bay be beach beam bean bear beat beautiful beauty because become bed bee '
      'beef been beer before began begin behave behavior behind being belief believe bell belong below belt '
      'bench bend benefit beside besides best bet betray better between beyond bible bicycle bid big bill '
      'billion bind biology bird birds birth bit bite bitter black blackboard blade blame blank blast bleed '
      'bless blind block blood blow blue board boast boat body boil bold bolt bomb bond bone bonus book '
      'boost boot border borrow boss both bother bottle bottom bounce bound bowl box boy brain branch brave '
      'bread break breakfast breath breathe breeze brick bridge brief bright bring broad broadcast broke '
      'broken broom brother brought brown brush bubble bucket budget build bullet bunch bundle burden burn '
      'burst bury bus bush business busy but butter button buy buyer by cabbage cabin cable cage cake '
      'calculate calendar call calm came camera camp campaign campus can canal cancel cancer candidate '
      'candle candy canvas cap capital captain capture car carbon card care career careful carpet carrot '
      'carry cart case cash cast castle casual cat catalog catch cattle cause cave cease ceiling celebrate '
      'cell cemetery cent center century ceremony certain chain chair chalk challenge champion chance '
      'change channel chaos chapter character charge charity charm chart chase cheap check cheek cheese '
      'chemical cherry chest chicken chief child childhood children chip chocolate choice choose chop '
      'church cigarette cinema circle circumstance cite citizen city civil claim class classic classroom '
      'clause clean clear clerk clever click client climate climb clinic clock close cloth clothe cloud '
      'club clue coach coast coat code coffee coin cold collapse collar colleague collect college colony '
      'color column combat combine come comedy comfort comic command comment commercial committee common '
      'communicate community company compare compete complain complete complex component compose compound '
      'computer concentrate concept concern concert conclude condition conduct conference confidence '
      'confirm conflict confuse congratulate connect conquer conscious consensus consider consist consonant '
      'constant consult contact contain contemporary content contest context continue contract contrast '
      'contribute control convenient conversation cook cookie cool cooperate cope copy core corn correct '
      'corridor cost cottage cotton couch could count country county couple courage course cousin cover '
      'covered cow crack craft crash crazy cream crease create creature credit crew cried crime crisis '
      'criterion critic crop cross crowd crucial cruel crush cry cucumber cultural culture cup curious '
      'current curtain curve cushion custom customer cut cute cycle daily dairy damage dance danger '
      'dangerous dare dark darkness data date daughter dawn day dead deadline deal dear death debate debt '
      'decade december decide decimal decision declare decline decorate decrease deep defeat defend deficit '
      'define degree delay delicious deliver demand democracy demonstrate dense dentist deny depart '
      'department depend deposit depression describe desert design desire desk despite destroy detail '
      'detect determine develop device devote diagram dialogue diamond diary dictionary did die diet differ '
      'different difficult dig digest digital dimension dining dinner direct direction dirt dirty disabled '
      'disagree disappear disaster discipline discount discover discuss disease dish dismiss display '
      'distance distant distinct distribute district disturb divide divorce do doctor document does dog '
      'doll dolphin domain donate done door dose double doubt down download dozen draft drag drama draw '
      'dream dress drift drill drink drive driver drop drown drum dry duck due dull dump during dust duty '
      'dynamic each eager eagle ear early earn earth earthquake ease east easy eat echo ecology economic '
      'edge edit edition educate education effect efficient effort egg eight eighteen eighty either elbow '
      'elder elect electric elegant element elephant elevator eleven eliminate elite else elsewhere embrace '
      'emerge emergency emotion emphasis empire employ empty enable encounter end enemy energy enforce '
      'engage engine english enhance enjoy enormous enough ensure enter entertain entire entrance entry '
      'envelope episode equal equate equip equipment era eraser error escape especially essay essential '
      'establish estate estimate ethics ethnic evaluate even evening event ever every evidence evil exact '
      'exam examine example exceed excellent except exchange excite excuse executive exercise exhibit exist '
      'exit expand expect expense expensive experience experiment expert explain explode explore export '
      'expose express extend extra extreme eye fabric face facility fact factor factory fade fail faint '
      'fair faith fall false familiar family famous fancy fantastic far fare farm farmer fashion fast fat '
      'fate father fault favorite fear feather feature february federal fee feed feel feet fell fellow felt '
      'female fence festival fetch fever few fiber fiction field fierce fifteen fifth fifty fight figure '
      'file fill film filter final finally finance find fine finger finish fire firm first fiscal fish '
      'fishing fit fitness five fix flag flame flash flat flavor flee fleet flesh flight float flood floor '
      'flour flow flower fluent fluid fly focus fog fold folk follow fond food fool foot for force foreign '
      'forest forget forgive fork form formal former fort fortune forty forward fossil found foundation '
      'fountain four fourteen fourth fraction frame framework free freeze frequency frequent fresh friction '
      'friday friend friends frog from front frost fruit fuel fulfill full fun function fundamental funeral '
      'funny furniture further future gain galaxy gallery gamble game gap garage garden garlic gas gate '
      'gather gave general generous genius genre gentle genuine geography gesture get ghost giant gift girl '
      'give glad glance glass global glory glove go goal goat god gold golden golf gone good gorgeous got '
      'govern government grab grade grain grand grandma grandpa grant grape graph grasp grass grateful '
      'grave gravity gray great greedy green greet grew grief grin grip grocery ground group grow growth '
      'guarantee guard guess guest guide guilty guitar gun guy gym habit had hair half hall hand handle '
      'hang happen happened happy harbor hard hardly harm harvest has hat hate have hazard he head heal '
      'health healthy hear heard heart heat heaven heavy heel height held helicopter hell hello helmet help '
      'hence her herb here hero hesitate hidden hide high highway hill him himself hint hire his history '
      'hit hobby hockey hold hole holiday hollow holy home homework honest honey honor hook hope horizon '
      'horn horror horse hospital host hot hotel hour hours house how however huge human humor hundred '
      'hungry hunt hurricane hurry hurt husband hypothesis ice icon idea ideal identify idle if ignore ill '
      'illegal illness illustrate image imagine immediate immigrant immune impact implement imply import '
      'important impose impress improve in incentive inch incident include income increase indeed index '
      'indian indicate individual indoor industrial industry infant infect infection inflation influence '
      'inform ingredient inherit initial injury inner innocent input insect insert inside insist inspect '
      'inspire install instance instant instead instrument insult insurance intellectual intelligence '
      'intend intense interact interaction interest internal international internet interpret interrupt '
      'interval interview into introduce invent invest investigate invite involve iron is island issue it '
      'item its itself jacket jail jam january japanese jar jazz jealous jeans jet jewel job join joint '
      'joke journal journey joy judge juice july jump june jungle junior jury just justice keen keep kept '
      'kernel kettle key kick kid kill kind king kingdom kiss kit kitchen knee knew knife knock know '
      'knowledge label labor lack ladder lady lake lamp land landscape lane language lap large largely '
      'laser last late later laugh laundry law lawn lawsuit layer lazy lead leader leaf league lean learn '
      'least leather leave lecture left leg legal leisure lemon lend length lens less lesson let letter '
      'lettuce level liberal liberty library license lid lie life lift light lightning like limit line link '
      'lion lip liquid list listen literature little live lively load loan local locate lock log lone '
      'lonely long look loose lose loss lost lot loud lounge love lovely lover low lower loyal luck luggage '
      'lumber lunch lung luxury machine mad made magazine magic magnet mail main maintain major make male '
      'mall mammal man manage manner manual many map march margin marine mark market marriage married marry '
      'mask mass master match material math mathematics matter maximum may maybe me meal mean measure meat '
      'mechanic mechanism medal media medical medicine medium meet melody melon member memory men mental '
      'mention menu merchant mere merit mess message metal method middle might mild mile military milk mill '
      'million mind mine minimum minor minute miracle mirror miss mission mistake mix mobile mode model '
      'modest moisture mom moment monday money monitor monkey month mood moon moral more moreover morning '
      'mosquito most mostly mother motion motor mount mountain mountains mouse mouth move movie much mud '
      'multiple multiply muscle museum music must mutual my myself mystery myth nail naked name napkin '
      'narrow nation native natural nature near nearby nearly neck need negative neglect negotiate neighbor '
      'neither nerve nervous nest net network neutral never nevertheless new news newspaper next nice niece '
      'night nine nineteen ninety no noble nobody nod noise none noodle noon nor normal north nose not '
      'notable note notebook nothing notice notion novel november now nuclear number numeral nurse nut obey '
      'object obligation observe obtain obvious occasion occupation occupy occur ocean october odd of off '
      'offer office officer official often oh oil old olympic omit on once one onion online only onto open '
      'operate opinion opponent opportunity oppose option or orange orbit order ordinary organ origin other '
      'others otherwise ought our ourselves out outcome outdoor outer output outside oven over overall '
      'overcome owe own owner oxygen pace pack package page pain paint pair palace pale palm pan panel '
      'panic pant paper parade paragraph parcel parent park part participant particular partly partner '
      'party pass passage passed passenger passion past pasta patch path patient patrol pattern pause pay '
      'peace peach peak peanut pear pearl peer pen penalty pencil penguin pension people pepper perceive '
      'percent perfect perform perhaps period permanent permit person personal persuade pet phase '
      'phenomenon philosophy phone photo phrase physical piano pick picnic picture pie piece pig pile pill '
      'pilot pine pink pioneer pipe pitch pity pizza place plain plan plane planet plant plastic plate '
      'platform play player pleasant please pleasure plenty plot plus pocket poem poet poetry point poison '
      'pole police policy polite poll pollution pool poor popular population porch pork port portion pose '
      'position positive possess possibility possible post pot potato potential pound pour poverty powder '
      'power practical practice praise pray predict prefer pregnancy premise preparation prepare presence '
      'present president press pressure pretend pretty prevent previous price pride priest primarily prime '
      'prince principal print prior prison private prize probable probably problem procedure proceed '
      'process produce products profession professor profit program progress project promise prompt proof '
      'proper property proposal prospect protect proud prove provide psychology public publication publish '
      'pull pulled pulse pump pumpkin punish punishment purchase pure purple purpose pursue push put puzzle '
      'pyramid qualify quality quantity quarter queen question questions quick quickly quiet quit quite '
      'quote rabbit race radio rail rain raise ran range rank rapid rare rate rather ratio raw reach '
      'reached react read ready real realize really realm reason rebel recall receive recent recipe '
      'recognize recommend record recover recycle red reduce reflect reform refrigerator refuse regard '
      'region register regret regular regulate reinforce reject relate relation relative relax release '
      'relevant relief rely remain remark remember remind remote remove rent repair repeat replace reply '
      'report represent republic request require rescue research resemble reservation resident resist '
      'resolution resolve resort resource respect respond responsibility rest restaurant restore restrict '
      'result resume retain retire return reveal revenue review reward rhythm rib rice rich rid ride rifle '
      'right rigid ring riot ripe rise risk rival river road roar roast robot rock rocket role roll roof '
      'room root rope rose rough round route routine row royal rub rude rule ruler rumor run rural rush '
      'rust sack sacred sad safe said sail salad salary sale salmon salt salty same sample sanction sand '
      'sat satisfaction satisfy saturday sauce save saw say scale scan scared scenario scene schedule '
      'scheme scholar school science scissors score scratch scream screen script sculpture sea search '
      'season seat second secret section sector secure see seed seek seem seen segment seize select self '
      'selfish sell seminar send senior sense sensitive sent sentence separate september sequence series '
      'serious serve service session set settle seven seventeen seventy several severe sew sex shade shadow '
      'shake shall shallow shame shape share shark sharp she sheep sheet shelf shell shelter shift shine '
      'ship shirt shock shoe shoot shop shore short shot should shoulder shout show shower shut shy sick '
      'side sigh sight sign signal significance silence silent silk silly silver similar simple since sing '
      'singer single sink sir sister sit situation six sixteen sixty size ski skill skin skirt sky slave '
      'sleep slice slide slight slim slip slope slow slowly small smart smell smile smoke smooth snake snap '
      'snow so soap soccer social society sock soda soft software soil solar soldier solid solution solve '
      'some something sometimes son song soon sophisticated sore sorry sort soul sound soup sour source '
      'south space spare speak special species specific speech speed spell spend sphere spicy spill spin '
      'spirit split spokesman sponsor spoon sport spot spread spring square squeeze stability stable staff '
      'stage stair stairs stake stamp stand star stare start state statement station statue status stay '
      'stead steady steak steal steam steel steep stem step stick still sting stir stock stomach stone stop '
      'storage store storm story straight strange strategy strawberry stream street strength stress stretch '
      'strict strike string strip stroke strong structure struggle student studio study stuff stupid style '
      'subject submit substance succeed success such sudden suffer sugar suggest suicide suit summer sun '
      'sunday super supermarket supply support suppose supreme sure surface surgery surprise surround '
      'survey survive sushi suspect sustain swallow swear sweat sweep sweet swim swing switch syllable '
      'symbol symptom system table tactic tail take tale talent talk tall tank tap tape target task taste '
      'tax taxi tea teach teacher team tear technical technique technology teen telephone telescope tell '
      'temperature temple temporary ten tend tennis tension tent term terrible territory test text textbook '
      'than thank that the theater their them theme then theory therapy there therefore these they thick '
      'thief thin thing things think third thirsty thirteen thirty this thorough those though thought '
      'thousand threat three throat through throw thumb thursday thus ticket tide tie tiger tight tile till '
      'timber time tin tiny tip tire tired title to toast tobacco today toe together toilet told tomato '
      'tomorrow tone tongue tonight too took tool tooth top topic toss total touch tough tour toward towel '
      'tower town toy trace track trade tradition traffic trail train transfer transform translate '
      'transport trap travel treat treaty tree trend trial tribe trick trigger trip troop trouble truck '
      'true truly trunk trust truth try tube tuesday tumor tune tunnel turkey turn tutor twelve twenty '
      'twice twin two type typical ugly ultimate umbrella unable unaware uncle uncover under undergo '
      'understand undo uniform union unique unit united universe university unknown unless unlike unlikely '
      'until unusual up update upgrade upon upper upset urban urge us use used useful user usual usually '
      'utility vacation valley valuable value van variety various vary vast vegetable vehicle venture '
      'verbal verdict version versus very vessel veteran via victim victory video view village violate '
      'violence violin virtual virus visible vision visit visual vital voice volcano volume volunteer vote '
      'voter vowel voyage vulnerable wage waist wait wake walk wall wander want war ward warm warn was wash '
      'waste watch water wave waves way we weak wealth weapon wear weather weave wedding wednesday week '
      'weekend weigh weight welcome welfare well went were west wet whale what whatever wheat wheel when '
      'whenever where whereas whether which while whisper white who whole whom whose why wide wife wild '
      'will win wind window wine wing winner winter wipe wire wisdom wise wish with withdraw within without '
      'witness wolf woman wonder wood wooden wool word words work worker world worried worry worse worst '
      'worth would wound wrap wrist write writer written wrong wrote yard yeah year years yell yellow yes '
      'yesterday yet yield you young your youth zebra zero zone ';

  static const _supplement =
      'environment government development information education experience important different difficult necessary possible probably recently especially actually finally usually certainly completely directly immediately suddenly carefully quietly happily easily really truly science society culture history language question problem answer example sentence paragraph dictionary library hospital station airport restaurant supermarket convenience refrigerator television computer internet smartphone technology energy resource pollution climate weather season yesterday tomorrow weekend holiday birthday century decade generation population industry agriculture economy politics religion philosophy psychology mathematics geography biology chemistry physics literature vocabulary grammar pronunciation conversation communication international national local global general special particular available responsible comfortable convenient dangerous delicious beautiful wonderful excellent fantastic interesting exciting surprising amazing favorite popular famous traditional modern ancient natural artificial chemical physical mental social political economic cultural historical scientific medical however therefore moreover furthermore nevertheless otherwise meanwhile instead besides firstly secondly';

  static final Set<String> dictionary = {
    ..._wordsText.split(' '),
    ..._supplement.split(' '),
  };

  static int get dictionarySize => dictionary.length;

  static bool isCorrect(String word, {Set<String> extra = const {}}) {
    final w = word.trim().toLowerCase();
    if (w.isEmpty) return true;
    if (dictionary.contains(w) || extra.contains(w)) return true;
    // Common inflections of dictionary words.
    for (final suffix in const [
      's',
      'es',
      'ed',
      'd',
      'ing',
      'er',
      'est',
      'ly',
      'ies',
    ]) {
      if (w.endsWith(suffix) && w.length > suffix.length + 2) {
        var stem = w.substring(0, w.length - suffix.length);
        if (dictionary.contains(stem)) return true;
        if (dictionary.contains('${stem}e')) return true;
        if (suffix == 'ies' && dictionary.contains('${stem}y')) return true;
        // Doubled final consonant: running -> run.
        if (stem.length > 2 &&
            stem[stem.length - 1] == stem[stem.length - 2] &&
            dictionary.contains(stem.substring(0, stem.length - 1))) {
          return true;
        }
      }
    }
    return false;
  }

  /// Damerau-Levenshtein distance (insert/delete/substitute/transpose).
  static int editDistance(String a, String b) {
    final m = a.length, n = b.length;
    if ((m - n).abs() > 3 && m > 3 && n > 3) {
      // Still compute exactly; dictionary scan pre-filters by length.
    }
    var prev2 = List<int>.filled(n + 1, 0);
    var prev = List<int>.generate(n + 1, (j) => j);
    var cur = List<int>.filled(n + 1, 0);
    for (var i = 1; i <= m; i++) {
      cur[0] = i;
      for (var j = 1; j <= n; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var best = prev[j] + 1;
        if (cur[j - 1] + 1 < best) best = cur[j - 1] + 1;
        if (prev[j - 1] + cost < best) best = prev[j - 1] + cost;
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
          if (prev2[j - 2] + 1 < best) best = prev2[j - 2] + 1;
        }
        cur[j] = best;
      }
      final tmp = prev2;
      prev2 = prev;
      prev = cur;
      cur = tmp;
    }
    return prev[n];
  }

  /// Correction candidates for a misspelled [word], best first.
  /// Capitalisation of the input is mirrored in the suggestions.
  static List<String> suggest(
    String word, {
    int max = 5,
    Set<String> extra = const {},
  }) {
    final w = word.trim().toLowerCase();
    if (w.isEmpty || isCorrect(w, extra: extra)) return const [];
    final maxDist = w.length <= 4 ? 1 : 2;
    final scored = <(int, int, String)>[]; // (distance, lengthDiff, word)
    for (final cand in dictionary) {
      if ((cand.length - w.length).abs() > maxDist) continue;
      if (cand[0] != w[0] &&
          editDistance(cand[0], w[0]) > 0 &&
          cand.length > 3) {
        // Allow different first letter only via transposition-like edits;
        // cheap pre-filter: same first letter, or swapped first two.
        final swapped = w.length > 1 && cand.startsWith(w[1]);
        if (!swapped) continue;
      }
      final d = editDistance(w, cand);
      if (d <= maxDist) scored.add((d, (cand.length - w.length).abs(), cand));
    }
    for (final cand in extra) {
      final d = editDistance(w, cand.toLowerCase());
      if (d <= maxDist) scored.add((d, 0, cand.toLowerCase()));
    }
    scored.sort((a, b) {
      final byDist = a.$1.compareTo(b.$1);
      if (byDist != 0) return byDist;
      final byLen = a.$2.compareTo(b.$2);
      return byLen != 0 ? byLen : a.$3.compareTo(b.$3);
    });
    return scored.take(max).map((e) => _mirrorCase(word.trim(), e.$3)).toList();
  }

  static String _mirrorCase(String original, String suggestion) {
    if (original.isEmpty) return suggestion;
    if (original == original.toUpperCase() &&
        original != original.toLowerCase()) {
      return suggestion.toUpperCase();
    }
    final first = original[0];
    if (first == first.toUpperCase() && first != first.toLowerCase()) {
      return convertCase(suggestion, CaseStyle.capitalized);
    }
    return suggestion;
  }

  /// Check every English word in [text]; returns issues with offsets.
  static List<SpellIssue> checkText(
    String text, {
    Set<String> extra = const {},
  }) {
    final issues = <SpellIssue>[];
    for (final m in RegExp(r"[A-Za-z]+(?:'[A-Za-z]+)?").allMatches(text)) {
      final word = m.group(0)!;
      final base = word.split("'").first;
      if (base.length < 2) continue;
      if (!isCorrect(base, extra: extra)) {
        issues.add(
          SpellIssue(
            word: word,
            offset: m.start,
            suggestions: suggest(base, extra: extra),
          ),
        );
      }
    }
    return issues;
  }

  // ---- case helpers ----

  static String convertCase(String text, CaseStyle style) => switch (style) {
    CaseStyle.lower => text.toLowerCase(),
    CaseStyle.upper => text.toUpperCase(),
    CaseStyle.capitalized =>
      text.isEmpty
          ? text
          : text[0].toUpperCase() + text.substring(1).toLowerCase(),
    CaseStyle.title => text.replaceAllMapped(
      RegExp(r'[^\s]+'),
      (m) => convertCase(m.group(0)!, CaseStyle.capitalized),
    ),
    CaseStyle.sentence =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1),
    CaseStyle.toggle => text.split('').map((c) {
      final up = c.toUpperCase(), lo = c.toLowerCase();
      return c == up && c != lo ? lo : up;
    }).join(),
  };

  static bool isAllUpper(String s) =>
      s.isNotEmpty && s == s.toUpperCase() && s != s.toLowerCase();
  static bool isAllLower(String s) =>
      s.isNotEmpty && s == s.toLowerCase() && s != s.toUpperCase();
  static bool isCapitalized(String s) =>
      s.length > 1 && isAllUpper(s[0]) && isAllLower(s.substring(1));
}
