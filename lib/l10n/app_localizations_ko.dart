// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get appTitle => 'UnEbb';

  @override
  String get cancel => '취소';

  @override
  String get delete => '삭제';

  @override
  String get save => '저장';

  @override
  String get start => '시작';

  @override
  String get errorGeneric => '문제가 발생했습니다. 다시 시도해 주세요.';

  @override
  String get errorNetwork => '인터넷 연결을 확인한 뒤 다시 시도해 주세요.';

  @override
  String get errorSessionExpired => '로그인이 만료되었습니다. 다시 로그인해 주세요.';

  @override
  String get errorAiUnavailable => 'AI 서비스가 지금 응답하지 않습니다. 잠시 후 다시 시도해 주세요.';

  @override
  String get errorClockSync =>
      '기기 시간이 맞지 않습니다. 날짜 및 시간을 자동으로 설정한 뒤 다시 시도해 주세요.';

  @override
  String get errorRateLimited => '요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.';

  @override
  String get offlineBanner => '오프라인 상태입니다. 저장된 데이터를 표시합니다.';

  @override
  String get offlineActionRequired => '인터넷 연결이 필요합니다.';

  @override
  String get refreshFailed => '새로고침하지 못했습니다. 저장된 데이터를 표시합니다.';

  @override
  String get navHome => '홈';

  @override
  String get navDecks => '덱';

  @override
  String get navSettings => '설정';

  @override
  String get dashboardGreeting => '오늘도 학습해 볼까요?';

  @override
  String get dashboardSubtitle => '복습으로 기억을 단단하게 만들어 보세요.';

  @override
  String get startReview => '복습 시작';

  @override
  String wordsDue(int count) {
    return '복습할 단어 $count개';
  }

  @override
  String get nothingDue => '복습할 단어가 없어요. 전체 복습으로 감을 유지해 보세요!';

  @override
  String get yourProgress => '학습 현황';

  @override
  String get statDecks => '덱';

  @override
  String get statWords => '단어';

  @override
  String get statMastered => '마스터';

  @override
  String get recentDecks => '최근 덱';

  @override
  String get seeAll => '전체 보기';

  @override
  String get noDecksYet => '아직 덱이 없어요';

  @override
  String get createFirstDeck => '첫 덱을 만들어 학습을 시작해 보세요!';

  @override
  String get createDeck => '덱 만들기';

  @override
  String wordCount(int count) {
    return '$count개 단어';
  }

  @override
  String get reviewOptionsTitle => '복습 시작';

  @override
  String get deckReviewTitle => '덱 복습';

  @override
  String get reviewWhichWords => '어떤 단어를 복습하시겠어요?';

  @override
  String get reviewDueOnly => '복습 시간이 된 단어만';

  @override
  String get reviewAllWords => '모든 단어';

  @override
  String get reviewAllWordsSubtitle => '새 단어와 약한 단어부터';

  @override
  String get reviewHowMany => '몇 개의 단어를 복습할까요?';

  @override
  String get quickSelect => '빠른 선택';

  @override
  String get review => '복습';

  @override
  String get voiceMode => '음성 모드';

  @override
  String get voiceModeEnabled => '음성 모드 활성화됨';

  @override
  String get voiceModeDisabled => '음성 모드 비활성화됨';

  @override
  String get speakingWord => '단어 읽는 중...';

  @override
  String get listeningForMeaning => '듣는 중... 뜻을 설명해주세요';

  @override
  String get listeningForTranslation => '듣는 중... 문장을 번역해주세요';

  @override
  String get tapMicToSpeak => '마이크를 탭해서 말하기';

  @override
  String get processing => '처리 중...';

  @override
  String get voiceModeInitFailed => '음성 모드 초기화 실패. 마이크 권한을 확인해주세요.';

  @override
  String get speakNow => '지금 말하세요';

  @override
  String get tapToStopListening => '탭해서 듣기 중지';

  @override
  String get tapToAnswer => '탭해서 답하기';

  @override
  String get doYouKnowThisWord => '이 단어를 아시나요?';

  @override
  String get sayYesOrNo => '네 또는 아니오로 대답하세요';

  @override
  String get listeningForYesNo => '듣는 중... 네 또는 아니오';

  @override
  String get iKnowIt => '알아요';

  @override
  String get iDontKnowIt => '몰라요';

  @override
  String get explainTheMeaning => '뜻을 설명해주세요';

  @override
  String get whatIsTheMeaning => '이 단어의 뜻은?';

  @override
  String get enterMeaningHint => '뜻을 입력하세요 (예: 인접한)';

  @override
  String get submitAnswer => '답변 제출';

  @override
  String get checkingYourAnswer => '답변 확인 중…';

  @override
  String get correctMeaning => '올바른 의미';

  @override
  String get nextWord => '다음 단어';

  @override
  String get preparingTranslationExercise => '번역 문제 준비 중…';

  @override
  String translateInto(String language) {
    return '$language로 번역하세요';
  }

  @override
  String hintUseWord(String word) {
    return '힌트: \"$word\" 사용';
  }

  @override
  String yourTranslationHint(String language) {
    return '$language 번역…';
  }

  @override
  String get submitTranslation => '번역 제출';

  @override
  String get evaluatingYourTranslation => '번역 평가 중…';

  @override
  String get generatingExplanation => '설명 생성 중…';

  @override
  String get wordExplanation => '단어 설명';

  @override
  String get definition => '정의';

  @override
  String get explanation => '설명';

  @override
  String get examples => '예문';

  @override
  String get synonyms => '동의어';

  @override
  String get collocations => '연어';

  @override
  String get commonMistakes => '흔한 실수';

  @override
  String get gotIt => '알겠어요';

  @override
  String get tapToReveal => '탭해서 보기';

  @override
  String get meaning => '의미';

  @override
  String get usage => '사용법';

  @override
  String get translation => '번역';

  @override
  String get wordUsage => '단어 활용';

  @override
  String get naturalness => '자연스러움';

  @override
  String get grammar => '문법';

  @override
  String get patternsToWatch => '주의할 패턴';

  @override
  String focusArea(String point) {
    return '집중할 부분: $point';
  }

  @override
  String get memoryStrong => '강함';

  @override
  String get memoryGood => '양호';

  @override
  String get memoryWeak => '약함';

  @override
  String get memoryCritical => '위험';

  @override
  String get memoryLearning => '학습 중';

  @override
  String get allCaughtUp => '모두 완료!';

  @override
  String get noDueWords => '현재 복습할 단어가 없습니다.\n나중에 다시 오거나 새 단어를 추가하세요.';

  @override
  String get reviewAllInstead => '전체 단어 복습하기';

  @override
  String get back => '뒤로';

  @override
  String get sessionComplete => '세션 완료!';

  @override
  String correctOutOf(int correct, int total) {
    return '$total개 중 $correct개 정답';
  }

  @override
  String get done => '완료';

  @override
  String get retry => '재시도';

  @override
  String get skipWord => '건너뛰기';

  @override
  String get finish => '종료';

  @override
  String get aiContentMissing => '이 단어의 AI 설명을 아직 불러오지 못했어요.';

  @override
  String get resumeSession => '세션 이어하기';

  @override
  String get resumeSessionTitle => '이전 세션을 이어서 하시겠습니까?';

  @override
  String resumeSessionMessage(int remaining, int completed) {
    return '완료되지 않은 복습 세션이 있습니다. $remaining개의 단어가 남아있습니다 ($completed개 완료됨).';
  }

  @override
  String get continueSession => '이어하기';

  @override
  String get startNewSession => '새로 시작';

  @override
  String get myDecks => '내 덱';

  @override
  String get errorLoadingDecks => '덱을 불러오지 못했습니다.';

  @override
  String get noDecksDescription => '첫 덱을 만들어 단어를 정리해 보세요.';

  @override
  String get deleteDeckTitle => '덱을 삭제할까요?';

  @override
  String deleteDeckMessage(String name) {
    return '\"$name\" 덱과 모든 단어가 삭제됩니다. 되돌릴 수 없습니다.';
  }

  @override
  String get deleteFailed => '삭제하지 못했습니다. 다시 시도해 주세요.';

  @override
  String get deckNotFound => '덱을 찾을 수 없습니다';

  @override
  String get noWordsYet => '아직 단어가 없어요';

  @override
  String get addFirstWordToDeck => '이 덱에 첫 단어를 추가해 보세요.';

  @override
  String get addWord => '단어 추가';

  @override
  String get deckName => '덱 이름';

  @override
  String get deckNameHint => '예: 토익 단어';

  @override
  String get deckNameRequired => '덱 이름을 입력해 주세요';

  @override
  String get deckDescription => '설명 (선택)';

  @override
  String get deckDescriptionHint => '어떤 용도의 덱인가요?';

  @override
  String duplicateDeckName(String name) {
    return '\"$name\" 덱이 이미 있습니다.';
  }

  @override
  String get language => '언어';

  @override
  String get learningLanguage => '학습 언어';

  @override
  String get nativeLanguage => '모국어';

  @override
  String get allWords => '전체 단어';

  @override
  String get noWordsHint => '아직 단어가 없어요.\n첫 단어를 추가해 보세요.';

  @override
  String get errorLoadingWords => '단어를 불러오지 못했습니다.';

  @override
  String get wordOrPhrase => '단어 또는 표현';

  @override
  String get wordHintExample => '예: ephemeral';

  @override
  String get wordRequired => '단어를 입력해 주세요';

  @override
  String get editWord => '단어 수정';

  @override
  String get definitionRequired => '정의를 입력해 주세요';

  @override
  String get definitionEditHelper =>
      '복습 채점의 기준이 되는 정의예요. AI 설명을 다시 만들어도 직접 고친 정의는 유지돼요.';

  @override
  String get saveChanges => '변경 사항 저장';

  @override
  String get deleteWordTitle => '단어를 삭제할까요?';

  @override
  String deleteWordMessage(String word) {
    return '\"$word\"을(를) 단어장에서 삭제할까요? 되돌릴 수 없습니다.';
  }

  @override
  String get wordNotFound => '단어를 찾을 수 없습니다.';

  @override
  String get wordDetail => '단어 상세';

  @override
  String get aiGenerating => 'AI 설명을 생성하는 중…';

  @override
  String get aiFailed => 'AI 설명을 생성하지 못했습니다.';

  @override
  String get aiMissing => '아직 AI 설명이 없는 단어입니다.';

  @override
  String get generateExplanation => '설명 생성';

  @override
  String get feedback => '피드백';

  @override
  String get wordAddedTitle => '단어 추가됨';

  @override
  String wordAddedSuccess(String word) {
    return '\"$word\"이(가) 단어장에 추가되었습니다!';
  }

  @override
  String get practiceNow => '바로 연습하기';

  @override
  String duplicateWordError(String word) {
    return '\"$word\"은(는) 이 단어장에 이미 있습니다.';
  }

  @override
  String duplicateWordInDeck(String word, String deck) {
    return '\"$word\"은(는) 이미 \"$deck\" 덱에 있습니다.';
  }

  @override
  String get duplicateWordErrorGeneral => '이 단어는 단어장에 이미 있습니다.';

  @override
  String get tagline => '기억에 맞춘 단어 학습';

  @override
  String get signIn => '로그인';

  @override
  String get email => '이메일';

  @override
  String get password => '비밀번호';

  @override
  String get noAccountSignUp => '계정이 없으신가요? 회원가입';

  @override
  String get createAccount => '계정 만들기';

  @override
  String get emailInvalid => '올바른 이메일 주소를 입력해 주세요';

  @override
  String get passwordTooShort => '비밀번호는 6자 이상이어야 합니다';

  @override
  String get checkEmailToConfirm => '이메일에서 계정을 인증한 뒤 로그인해 주세요.';

  @override
  String get invalidCredentials => '이메일 또는 비밀번호가 올바르지 않습니다.';

  @override
  String get emailNotConfirmed => '먼저 이메일 인증을 완료해 주세요.';

  @override
  String get userAlreadyExists => '이미 가입된 이메일입니다.';

  @override
  String get setUpProfile => '프로필 설정';

  @override
  String get editProfile => '프로필 수정';

  @override
  String get profileSubtitle => '맞춤 학습을 위해 사용됩니다.';

  @override
  String get displayName => '표시 이름';

  @override
  String get displayNameRequired => '표시 이름을 입력해 주세요.';

  @override
  String get startLearning => '학습 시작';

  @override
  String get settings => '설정';

  @override
  String get account => '계정';

  @override
  String get signOut => '로그아웃';

  @override
  String get signOutConfirmTitle => '로그아웃할까요?';

  @override
  String get signOutConfirmMessage => '정말 로그아웃하시겠어요?';

  @override
  String get about => '정보';

  @override
  String get version => '버전';

  @override
  String get nativeShort => '모국어';

  @override
  String get learningShort => '학습';

  @override
  String greetingName(String name) {
    return '$name님, 안녕하세요';
  }

  @override
  String dueNowLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '개 단어가 복습을 기다려요',
    );
    return '$_temp0';
  }

  @override
  String get memoryHealth => '기억 상태';

  @override
  String get addFirstWord => '첫 단어를 추가해 보세요.';

  @override
  String get addWordHelper => '뜻, 예문, 흔한 실수는 AI가 정리해 드려요.';

  @override
  String get answerIncorrect => '아쉬워요';

  @override
  String get verdictPass => '잘 기억했어요';

  @override
  String get verdictFail => '조금 더 연습해요';

  @override
  String get undoLastAnswer => '방금 한 답 되돌리기';

  @override
  String get moveOn => '그냥 넘어가기';

  @override
  String get writeASentence => '문장 만들기';

  @override
  String get writingPractice => '작문 연습';

  @override
  String get practiceNotGraded => '연습이라 이 단어의 복습 결과에는 반영되지 않아요.';

  @override
  String get errorPracticeUnavailable => '연습 문장을 만들지 못했어요. 다시 시도하거나 넘어가 주세요.';

  @override
  String get navListening => '듣기';

  @override
  String get listeningTitle => '듣기 연습';

  @override
  String get listeningIntro =>
      '내 수준에 맞는 짧은 문장을 듣고, 이해한 내용을 모국어나 배우는 언어로 적어 보세요.';

  @override
  String get listeningYourLevel => '내 레벨';

  @override
  String get listeningLevelAdapts => '연습할수록 자동으로 조절돼요';

  @override
  String listeningAnswered(int count) {
    return '$count문장 풀었어요';
  }

  @override
  String get listeningStartLevel => '어느 레벨부터 시작할까요?';

  @override
  String get listeningStartLevelHint => '정확하지 않아도 괜찮아요. 몇 문장 지나면 실력에 맞게 조절돼요.';

  @override
  String get cefrA1 => '입문';

  @override
  String get cefrA2 => '초급';

  @override
  String get cefrB1 => '중급';

  @override
  String get cefrB2 => '중상급';

  @override
  String get cefrC1 => '고급';

  @override
  String get cefrC2 => '최상급';

  @override
  String get listeningTopic => '주제';

  @override
  String get topicDailyLife => '일상';

  @override
  String get topicTravel => '여행';

  @override
  String get topicFood => '음식';

  @override
  String get topicWork => '일·학교';

  @override
  String get topicShopping => '쇼핑';

  @override
  String get topicHealth => '건강';

  @override
  String get topicHobbies => '취미';

  @override
  String get topicNews => '뉴스';

  @override
  String get topicAuto => '자동';

  @override
  String listeningWordsStillLevelling(String language) {
    return '$language 단어의 레벨을 아직 확인하고 있어요. 잠시 후 다시 시도해 주세요.';
  }

  @override
  String listeningNoWordsAtLevel(String language, String level) {
    return '$language 덱에 아직 $level 이하 단어가 없어요. 더 쉬운 단어를 넣으면 이 레벨에서 연습할 수 있어요.';
  }

  @override
  String get listeningNoWordsTitle => '듣기는 내 덱의 단어로 문장을 만들어요';

  @override
  String get listeningNoWordsMessage =>
      '먼저 덱에 단어를 넣어 주세요. 들리는 문장마다 그중 하나가 들어가요.';

  @override
  String get listeningGoToDecks => '덱으로 가기';

  @override
  String listeningNoWords(String language) {
    return '$language 덱에 단어를 넣으면 $language 듣기를 연습할 수 있어요.';
  }

  @override
  String get listeningCustomTopic => '직접 주제 입력';

  @override
  String get listeningLength => '한 번에 풀 문장 수';

  @override
  String listeningSentences(int count) {
    return '$count문장';
  }

  @override
  String get listeningStart => '듣기 시작';

  @override
  String get listeningPreparing => '문장을 준비하고 있어요…';

  @override
  String get listeningPreparingHint => '문장을 만들고 녹음하는 데 몇 초 걸려요.';

  @override
  String get listeningFinishing => '결과를 저장하고 있어요…';

  @override
  String get listeningListen => '듣기';

  @override
  String get listeningListenAgain => '다시 듣기';

  @override
  String get listeningSlower => '느리게';

  @override
  String get listeningStop => '멈춤';

  @override
  String listeningPlayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count번 들었어요',
      zero: '아직 안 들었어요',
    );
    return '$_temp0';
  }

  @override
  String get listeningHelpNote => '추가로 다시 듣거나 느리게 들으면 쉬운 문제로 계산돼요.';

  @override
  String get listeningAudioFailed => '음성을 재생하지 못했어요. 눌러서 다시 시도해 보세요.';

  @override
  String get listeningWhatDidYouHear => '무엇을 들었나요?';

  @override
  String listeningAnswerHint(String language) {
    return '모국어나 $language로 뜻을 적어 보세요';
  }

  @override
  String get listeningCheck => '확인';

  @override
  String get listeningDontKnow => '모르겠어요';

  @override
  String get listeningChecking => '이해한 내용을 확인하고 있어요…';

  @override
  String get listeningVerdictHigh => '잘 알아들었어요';

  @override
  String get listeningVerdictMid => '일부 알아들었어요';

  @override
  String get listeningVerdictLow => '대부분 놓쳤어요';

  @override
  String get listeningWhatWasSaid => '원문';

  @override
  String get listeningMeaning => '뜻';

  @override
  String get listeningYourAnswer => '내 답';

  @override
  String get listeningSkipped => '건너뜀';

  @override
  String get listeningPieces => '의미 단위';

  @override
  String get listeningCaught => '들음';

  @override
  String get listeningPartly => '일부';

  @override
  String get listeningMissed => '놓침';

  @override
  String get listeningHeardDifferently => '다르게 들은 부분';

  @override
  String listeningDictationMatch(int percent) {
    return '받아쓰기 일치율 $percent%';
  }

  @override
  String listeningLevelUp(String band) {
    return '레벨 업! 이제 $band예요';
  }

  @override
  String listeningLevelDown(String band) {
    return '당분간 $band로 조절했어요';
  }

  @override
  String get listeningNext => '다음 문장';

  @override
  String get listeningSeeResults => '결과 보기';

  @override
  String get listeningAverage => '평균 이해도';

  @override
  String listeningLevelChange(String from, String to) {
    return '레벨 $from → $to';
  }

  @override
  String listeningLevelSame(String band) {
    return '레벨 $band';
  }

  @override
  String get listeningWatchOut => '주의할 부분';

  @override
  String listeningUnsaved(int count) {
    return '결과 $count개를 저장하지 못했어요.';
  }

  @override
  String get listeningAgain => '한 번 더';

  @override
  String get listeningResumeTitle => '이어서 들을까요?';

  @override
  String listeningResumeMessage(int completed, int total, String topic) {
    return '지난번 \'$topic\' 연습에서 $total문장 중 $completed문장을 풀었어요.';
  }

  @override
  String get listeningErrorNegation => '부정 표현';

  @override
  String get listeningErrorTense => '시제';

  @override
  String get listeningErrorNumber => '숫자·시간';

  @override
  String get listeningErrorProperNoun => '이름·장소';

  @override
  String get listeningErrorFunctionWord => '조사·전치사 같은 작은 말';

  @override
  String get listeningErrorConnectedSpeech => '연음·축약';

  @override
  String get listeningErrorUnknownWord => '모르는 단어';

  @override
  String get listeningErrorSimilarSound => '비슷한 소리';

  @override
  String get listeningErrorSubjectObject => '누가 누구에게';

  @override
  String get listeningErrorMissedClause => '빠뜨린 부분';

  @override
  String get listeningErrorIntent => '말의 의도';
}
