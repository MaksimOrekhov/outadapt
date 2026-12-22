# Архив баланса · PRO-151

Исследование версии с золотом и автоматической эволюцией. Эти цифры относятся к старой экономике. Действующие проектные решения и критерии новых тестов собраны в [GDD 2.0](../GDD.md).

- [Аудит боевой модели](01-balance-audit.md)
- [Отчёт по исходным замерам](02-baseline-report.md)
- [Интерфейс адаптации](../adaptation-ux.md), [вакцина](../vaccine-experiment.md) и [приманка](../lure-experiment.md)
- [Визуальная проверка старого интерфейса](../pro150/README.md)

Прежние предложения по бою, эволюции, экономике и план внедрения доступны в [снимке документации до GDD 2.0](https://github.com/MaksimOrekhov/outadapt/tree/e667c75c122d677b6814bbd4ef225b0b312f0416/docs/balance). Там же сохранён исходный контекст исследования.

## Как воспроизвести

Из папки `godot` (Godot 4.7.2, консольная сборка; на Windows — `Godot_v4.7.2-stable_win64_console.exe`):

```bash
# полная матрица (324 ячейки × 10 сидов = 3240 партий; ~2 ч на 12 потоках)
GODOT=/d/Godot/Godot_v4.7.2-stable_win64_console.exe bash tests/balance_matrix.sh ../build/balance/runs 11 10
# сводные таблицы и CSV
python tests/balance_report.py ../build/balance/runs ../docs/balance/data
# лаборатория башен и сверка советника
/d/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/tower_lab.gd -- --out=../docs/balance/data/tower_lab.csv
# одна ячейка вручную
/d/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/balance_audit.gd -- --strategy=owner --difficulty=hard --family=hooks --seeds=10
```

Данные: [`data/runs.csv`](data/runs.csv) (одна строка на партию), [`data/waves.csv`](data/waves.csv) (средние по волнам), [`data/tables.md`](data/tables.md) (все сводные таблицы), [`data/tower_lab.csv`](data/tower_lab.csv), [`data/tower_lab_advisor.csv`](data/tower_lab_advisor.csv), [`data/commands.txt`](data/commands.txt) (точные команды всех ячеек). Сырые JSONL не коммитятся (≈ 30 МБ) и пересобираются командами выше.
