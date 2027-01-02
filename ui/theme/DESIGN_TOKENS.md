# MITYATA — дизайн-токены и дерево нод UI

Статус: план. Код UI этим документом пока не заменён. Значения сверены с `scripts/ui/glass/ui_tokens.gd` там, где они уже есть.

## 1. Токены

### Цвета

| Токен | Значение | Назначение |
|---|---|---|
| `bg.base` | `#0B0F14` | бетонный фон (резерв) |
| `surface.glass` | `#121820` @ 0.62 | подложка панелей, поверх blur |
| `surface.raised` | `#1A222C` @ 0.78 | активный элемент внутри стекла |
| `hairline` | `#FFFFFF` @ 0.08 | обводка 1 px |
| `text.primary` | `#F2F5F8` | заголовки, значения |
| `text.secondary` | `#8A96A3` | подписи |
| `accent` | `#FF1F5A` | неон: выбор, фокус, активная кнопка (сейчас в коде `#ff2e63`, решение ожидает подтверждения) |
| `accent.soft` | `#FF6C8C` | hover, подсветка |
| `danger` | `#FF5848` | только сброс и опасные действия |
| `success` | `#82E9BC` | только подтверждённые состояния |
| `scrim` | `#04080C` @ 0.55 | затемнение мира под модалками |

### Шрифты

| Роль | Шрифт | Размеры (px, база 1080p) |
|---|---|---|
| Заголовки, марка, пункты меню | Unbounded | 40 / 24 / 18 |
| UI-текст, подписи, кнопки | Onest | 16 / 14 (минимум) |
| Телеметрия, цифры, значения | Martian Mono (tabular) | 28 / 18 / 14 |

Файлы: `ui/fonts/` (импорт с MSDF).

### Геометрия

| Токен | Значение |
|---|---|
| Сетка | 8 px |
| Радиус: пункт меню / карточка / панель | 0 / 12 / 20 px |
| Обводка | 1 px, `hairline` |
| Blur стекла | 12 px, полуразрешение |
| Минимальная цель нажатия | 44 × 44 px |
| Длительность анимаций | 0.12 с (быстро), 0.22 с (база), ease-out |

### Правила Anti-Box

1. Не более двух уровней подложек одновременно (панель → элемент).
2. Текст без рамки. Рамка только у интерактивного элемента.
3. Разделители (линия 1 px) вместо карточек внутри панели.
4. Края панели растворяются градиентом; сплошного тёмного блока быть не должно.
5. Переключатель показывает состояние цветом и точкой, без слов «ВКЛ.» / «ВЫКЛ.».
6. Слайдер: трек 2 px, заливка `accent`, значение в Martian Mono справа.
7. Панели не перекрывают машину в центре экрана.
8. `danger` не используется как декор.

## 2. Слои и safe area

| Правило | Значение |
|---|---|
| 3D-мир и камера | без изменений |
| UILayer | `CanvasLayer`, `layer = 10`, поверх 3D |
| Центр экрана | зарезервирован под машину: панели не заходят в центральные 50% ширины |
| Левая зона | ≤ 320 px (при 1280 w) или ≤ 22% ширины |
| Правая зона | только тюнинг, ≤ 360 px; камера сдвигается через `_tuning_mix` |
| Safe area | `DisplayServer.get_display_safe_area()`, по умолчанию 24 px |
| Модалка | scrim затемняет мир, машина остаётся в кадре |
| Проверка | скриншоты 1280×720, 1920×1080, 21:9: машина в центре, bbox не перекрыт подложкой |

## 3. Дерево нод Godot 4

### Общий слой

```
UILayer (CanvasLayer, layer = 10)
├─ SafeArea (MarginContainer, full rect)
│  ├─ TopBar (HBoxContainer)       Brand (Label, Unbounded) · Status
│  ├─ LeftRail (VBoxContainer, w ≤ 320)
│  ├─ RightRail (VBoxContainer, w ≤ 360)
│  └─ BottomBar (HBoxContainer)    подсказки клавиш · действия
├─ ScreenHost (Control, full rect)  экраны переключаются через visible
└─ ModalHost (Control, full rect)   SettingsModal, подтверждения
```

### MainMenu (`ScreenHost/MainMenu`)

```
MainMenu (Control, full rect, mouse_filter = IGNORE)
├─ Title (Label, Unbounded 40)
├─ KineticMenu (VBoxContainer)
│  ├─ KineticMenuItem  «Старт»
│  ├─ KineticMenuItem  «Гараж»
│  ├─ KineticMenuItem  «Настройки»
│  └─ KineticMenuItem  «Выход»
└─ KeyHints (HBoxContainer)  KeyHint ×N
```

### GarageUI (`ScreenHost/GarageUI`)

```
GarageUI (Control, full rect, mouse_filter = IGNORE)
├─ LeftRail
│  ├─ CarSwitcher (HBoxContainer)  PrevButton · CarName · NextButton
│  ├─ PaintRow (HBoxContainer)     PaintButton (swatch) · PaintName
│  └─ StatsStrip (VBoxContainer)   TorqueCurve · TelemetryRow ×3
└─ BottomBar
   ├─ TuneButton
   └─ PlayButton
```

### TuningDrawer (`ScreenHost/GarageUI/TuningDrawer`, anchor right, w 360)

```
TuningDrawer (Control)
├─ Header (HBoxContainer)   Title (Unbounded 18) · CloseButton
├─ TabBar (SegmentedBar)    подписи полностью видны
├─ Content (ScrollContainer)
│  └─ Rows (VBoxContainer)
│     ├─ TelemetrySlider ×N
│     └─ ToggleSwitch ×N
└─ Footer (HBoxContainer)   ResetButton (danger) · ApplyButton (accent)
```

### SettingsModal (`ModalHost/SettingsModal`, visible = false)

```
SettingsModal (Control, full rect)
├─ Scrim (ColorRect, scrim, mouse_filter = STOP)
└─ Card (PanelContainer, glass, центр, max 560 px)
   ├─ Title (Label, Unbounded 24)
   ├─ Tabs (SegmentedBar)     Графика · Управление · Звук
   ├─ Rows (VBoxContainer)    Label + ToggleSwitch / TelemetrySlider
   └─ ButtonRow (HBoxContainer)  Cancel · Save
```

## 4. Компоненты

| Компонент | Заменяет | Сигналы (сохраняются) |
|---|---|---|
| `KineticMenuItem` | Button в меню | `pressed` |
| `SegmentedBar` | TabBar / ручные вкладки | `tab_changed(index)` |
| `TelemetrySlider` | HSlider | `value_changed(v)` |
| `TorqueCurve` | текущий график | нет, `set_curve(points)` |
| `ToggleSwitch` | CheckBox и «ВКЛ.» | `toggled(on)` |

Файлы: `ui/components/`.

## 5. Проверка дерева

Сделано по коду (`scenes/*.tscn`, `scripts/ui/*.gd`):

| Пункт | Результат |
|---|---|
| Глухие `Panel` / `PanelContainer` на весь экран в `scenes/` | Не найдены |
| `CanvasLayer` поверх 3D | Есть: `scenes/menu.tscn` → `UI` (CanvasLayer). В `scenes/main.tscn`: `Dashboard` (CanvasLayer), `PostFX` (CanvasLayer, layer 0) |
| Полноэкранные `draw_rect` в UI-скриптах | Найдено три, все полупрозрачные затемнения, не глухие панели: `main_menu.gd:570` (tab_overlay, SCRIM × анимация), `pause_menu.gd:218` и `:257` (SCRIM) |
| Полноэкранный `ColorRect` `Grade` в `main.tscn` | Постобработка с шейдером (`PostMat`), `mouse_filter = IGNORE` |

Замечания:
- Дерево из раздела 3 — целевое. В текущих сценах его ещё нет, поэтому проверка касается существующего кода.
- Полноэкранные затемнения допустимы, если они не глухие. Их стоит оставить в модалках и сделать `mouse_filter = STOP` только там, где они перехватывают ввод.
- `PostFX` и `UI` уже создают слои поверх 3D; новая `UILayer` должна использовать тот же подход, а не добавлять второй слой с тем же `layer`.
- Godot здесь не запускается, визуальная проверка (скриншоты 1280×720, 1920×1080, 21:9) за вами.
