#!/usr/bin/env python3
"""Compile live banks plus persistence logic; isolate Firebase/UI from model checks."""
from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
source=(ROOT/'Quiz/QuizList/QuizIncorrectAnswerListView.swift').read_text()
local=source[source.index('enum LocalReviewCategory'):source.index('enum ReviewAnalytics')]
level_source=(ROOT/'App/PentagonShape.swift').read_text()
level_start=level_source.index('enum QuizLevel:')
level_end=level_source.index('\n}',level_start)+2
stubs='import Foundation\n'+level_source[level_start:level_end]+'\n'+'''
@MainActor final class AppState { static let shared = AppState(); var isSubscribed = false }
'''
incorrect=(ROOT/'Quiz/QuizView.swift').read_text();stubs+=incorrect[incorrect.index('struct IncorrectAnswer {'):incorrect.index('\nstruct ViewPositionKey0')]
files=['QuizQuestion','ReviewQuestionContent','ReviewQuestionContentPayload','DailyReviewStore','DailyQuickQuizStore','LearningEntryContext','HomeLearningActivity',
       'ReviewAccessPolicy','ITPassportQuestionBank','FundamentalQuestionBank','AppliedQuestionBank',
       'QuestionBankHistoricalRevisions','AdditionalExamCatalog','AdditionalExamQuestionBankSG',
       'AdditionalExamQuestionBankSC','AdditionalExamQuestionBankNW','AdditionalExamQuestionBankDB','AdditionalExamQuestionBankSGExpansion','AdditionalExamQuestionBankSCExpansion','AdditionalExamQuestionBankNWExpansion','AdditionalExamQuestionBankDBExpansion','QuestionBankReviewCatalog','WeaknessCourse','WeaknessCourseCatalog','CourseCloudCodec']
files += [name+'QuestionBank'+section for name in ['ITPassport','Fundamental','Applied'] for section in ['Basic','Technology','Strategy','Management']]
with tempfile.TemporaryDirectory(prefix='question-revision-tests-') as temp:
 path=Path(temp);(path/'LocalCache.swift').write_text(stubs+'\n'+local)
 subprocess.run(['xcrun','swiftc','-whole-module-optimization',*[str(ROOT/'Quiz'/f'{f}.swift') for f in files],
                 str(path/'LocalCache.swift'),str(ROOT/'Tests/ReviewQuestionRevisionTests.swift'),'-o',str(path/'tests')],check=True)
 subprocess.run([str(path/'tests'),str(ROOT/'Tests/Fixtures/question-revision-history.json')],check=True)
