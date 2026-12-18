#!/usr/bin/env python3
"""Exercise live question banks, review persistence and shared review allowances offline."""
from pathlib import Path
import subprocess
import tempfile
import ipaddress
import json
import sqlite3
ROOT = Path(__file__).resolve().parents[1]
levels = (ROOT / 'App/PentagonShape.swift').read_text()
a = levels.index('enum QuizLevel:'); b = levels.index('\n}', a) + 2
local = (ROOT / 'Quiz/QuizList/QuizIncorrectAnswerListView.swift').read_text()
local = local[local.index('enum LocalReviewCategory'):local.index('enum ReviewAnalytics')]
quiz = (ROOT / 'Quiz/QuizView.swift').read_text()
aq = quiz.index('struct IncorrectAnswer {'); bq = quiz.index('\nstruct ViewPositionKey0', aq)
support = 'import Foundation\n' + levels[a:b] + '\n' + quiz[aq:bq] + '\n' + local
support += '\n@MainActor final class AppState { static let shared = AppState(); var isSubscribed = false }\n'
result = (ROOT / 'Quiz/QuizResultView.swift').read_text()
ar = result.index('extension QuizLevel {'); br = result.index('\nstruct LevelUpConfetti', ar)
support += result[ar:br]
files = ['QuizQuestion', 'ReviewQuestionContent', 'ReviewQuestionContentPayload', 'DailyReviewStore',
         'DailyQuickQuizStore', 'LearningAnalytics', 'LearningSyncQueue', 'LearningEntryContext', 'HomeLearningActivity', 'ReviewAccessPolicy',
         'ITPassportQuestionBank', 'FundamentalQuestionBank', 'AppliedQuestionBank',
         'QuestionBankHistoricalRevisions', 'QuestionBankReviewCatalog', 'AdditionalExamCatalog', 'AdditionalExamReviewStore',
         'WeaknessCourse', 'WeaknessCourseCatalog', 'CourseCloudCodec']
files += [exam+'QuestionBank'+section for exam in ['ITPassport','Fundamental','Applied']
          for section in ['Basic','Technology','Strategy','Management']]
files += ['AdditionalExamQuestionBank'+exam+suffix for exam in ['SG','SC','NW','DB'] for suffix in ['', 'Expansion']]
files += ['PracticeMonsterNames']
with tempfile.TemporaryDirectory(prefix='additional-exams-') as directory:
    path = Path(directory)
    (path/'Support.swift').write_text(support)
    subprocess.run(['xcrun', 'swiftc', '-whole-module-optimization',
                    *[str(ROOT/'Quiz'/f'{f}.swift') for f in files], str(path/'Support.swift'),
                    str(ROOT/'Tests/AdditionalExamTests.swift'), '-o', str(path/'tests')], check=True)
    import runpy
    reference = runpy.run_path(str(ROOT/'Scripts/additional-exam-reference.py'))['build_reference']()
    (path/'reference.json').write_text(json.dumps(reference, ensure_ascii=False))
    subprocess.run([str(path/'tests'), str(path/'reference.json')], check=True)
