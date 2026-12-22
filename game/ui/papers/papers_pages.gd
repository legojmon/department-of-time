class_name PapersPages
## Builds the four pages of the clipboard from a [PapersModel]: the work order, the
## collected papers, the recovered memories and the day's record (doc 20 §5). Every page is
## print on paper, so it uses the "Print" label variations.


## The work order: header fields, the instructions with their tick boxes, and the approval
## box that gets stamped when every instruction is done.
static func orders(model: PapersModel) -> Control:
	var page: VBoxContainer = _page("hud.papers.order_title", "hud.papers.order_sub")
	var order: Dictionary = model.order()
	var stage_id: StringName = order["stage_id"]
	var floor_label: String = order["floor_label"]
	var department_key: String = order["department_key"]
	var title_key: String = order["title_key"]
	if stage_id.is_empty():
		page.add_child(_empty_note("hud.papers.no_order"))
		return page
	var fields: GridContainer = GridContainer.new()
	fields.columns = 2
	fields.add_theme_constant_override(&"h_separation", 28)
	fields.add_theme_constant_override(&"v_separation", 6)
	page.add_child(fields)
	_field(fields, "hud.papers.floor", floor_label, &"PrintNumeralLabel", false)
	_field(fields, "hud.papers.department", department_key, &"PrintOfficialLeadLabel")
	_field(fields, "hud.papers.zone", title_key, &"PrintOfficialLeadLabel")
	page.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
	page.add_child(UiBuild.label("hud.papers.objectives", &"PrintTrackedLabel"))
	for objective: Dictionary in model.objectives():
		var row: HBoxContainer = UiBuild.hbox(10)
		var done: bool = objective["done"]
		var text_key: String = objective["text_key"]
		var tick: TickBox = TickBox.new()
		tick.set_ticked_now(done)
		row.add_child(tick)
		var text: Label = UiBuild.label(text_key, &"PrintLeadLabel")
		if done:
			text.modulate.a = 0.6
		row.add_child(text)
		page.add_child(row)
	page.add_child(UiBuild.spacer())
	var approval: HBoxContainer = UiBuild.hbox(0)
	approval.add_child(UiBuild.spacer())
	approval.add_child(_approval_box(model.all_done()))
	page.add_child(approval)
	return page


## Collected papers, in the order they were filed; handwritten ones in the pen face.
static func documents(model: PapersModel) -> Control:
	var page: VBoxContainer = _page("hud.papers.documents", "")
	var filed: Array[Dictionary] = model.documents()
	if filed.is_empty():
		page.add_child(_empty_note("hud.papers.no_documents"))
		return page
	for document: Dictionary in filed:
		var card: VBoxContainer = UiBuild.vbox(4)
		var title_key: String = document["title_key"]
		var body_key: String = document["body_key"]
		var handwritten: bool = document["handwritten"]
		card.add_child(UiBuild.label(title_key, &"PrintOfficialLeadLabel"))
		var body: Label = UiBuild.label(body_key, &"HandLabel" if handwritten else &"PrintLabel")
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(760.0, 0.0)
		card.add_child(body)
		card.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
		page.add_child(card)
	return page


## Recovered memories in slots, oldest first; an empty slot shows the return time.
static func memories(model: PapersModel) -> Control:
	var page: VBoxContainer = _page("hud.papers.memory_title", "")
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 18)
	grid.add_theme_constant_override(&"v_separation", 18)
	page.add_child(grid)
	var found: Array[Dictionary] = model.memories()
	for index: int in PapersModel.MEMORY_SLOTS:
		var slot: PanelContainer = _slot_frame()
		var column: VBoxContainer = UiBuild.vbox(4)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_child(column)
		var number: Label = UiBuild.value_label("%02d" % (index + 1), &"PrintGaugeSmallLabel")
		number.modulate.a = 0.6
		column.add_child(number)
		if index < found.size():
			var memory: Dictionary = found[index]
			var title_key: String = memory["title_key"]
			var title: Label = UiBuild.label(title_key, &"PrintOfficialLeadLabel")
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(title)
		else:
			var empty: Label = UiBuild.label("hud.papers.memory_empty", &"PrintCaptionLabel")
			column.add_child(empty)
			var clock: Label = UiBuild.value_label(
				UiFormat.clock(model.return_ms_of_day()), &"PrintGaugeLabel"
			)
			clock.modulate.a = 0.45
			column.add_child(clock)
		grid.add_child(slot)
	return page


## The day's record: the amount remitted today in large numerals and one line per
## remittance.
static func record(model: PapersModel) -> Control:
	var page: VBoxContainer = _page("hud.papers.record_title", "")
	var summary: HBoxContainer = UiBuild.hbox(48)
	page.add_child(summary)
	summary.add_child(
		_figure("hud.papers.record_today", UiFormat.amount(model.remitted_total_ms()))
	)
	summary.add_child(_figure("hud.papers.record_count", UiFormat.thousands(model.remits().size())))
	summary.add_child(_figure("hud.papers.record_rank", "—"))
	page.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
	var remits: Array[Dictionary] = model.remits()
	if remits.is_empty():
		page.add_child(_empty_note("hud.papers.record_none"))
		return page
	for index: int in remits.size():
		var remit: Dictionary = remits[index]
		var row: HBoxContainer = UiBuild.hbox(16)
		row.add_child(UiBuild.value_label("%02d" % (index + 1), &"PrintGaugeSmallLabel"))
		var title_key: String = remit["title_key"]
		row.add_child(UiBuild.label(title_key, &"PrintOfficialLeadLabel"))
		row.add_child(UiBuild.spacer())
		var amount_ms: int = remit["amount_ms"]
		var ledger: Label = UiBuild.value_label(
			TimeUnits.format_ledger(amount_ms), &"PrintGaugeSmallLabel"
		)
		ledger.modulate.a = 0.55
		ledger.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ledger)
		var amount: Label = UiBuild.value_label(UiFormat.amount(amount_ms), &"PrintGaugeLabel")
		amount.custom_minimum_size = Vector2(150.0, 0.0)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(amount)
		page.add_child(row)
		page.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
	return page


static func _page(title_key: String, sub_key: String) -> VBoxContainer:
	var page: VBoxContainer = UiBuild.vbox(12)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var header: HBoxContainer = UiBuild.hbox(16)
	page.add_child(header)
	header.add_child(UiBuild.label(title_key, &"PrintTitleLabel"))
	if not sub_key.is_empty():
		var sub: Label = UiBuild.label(sub_key, &"PrintTrackedLabel")
		sub.size_flags_vertical = Control.SIZE_SHRINK_END
		header.add_child(sub)
	page.add_child(UiBuild.rule(UiStyle.PRINT, 2.0))
	return page


static func _field(
	grid: GridContainer,
	caption_key: String,
	value: String,
	variation: StringName,
	translate: bool = true
) -> void:
	var caption: Label = UiBuild.label(caption_key, &"PrintCaptionLabel")
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(caption)
	var shown: Label = UiBuild.label(value, variation)
	if not translate:
		shown.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	grid.add_child(shown)


static func _figure(caption_key: String, value: String) -> Control:
	var column: VBoxContainer = UiBuild.vbox(0)
	column.add_child(UiBuild.label(caption_key, &"PrintCaptionLabel"))
	var shown: Label = UiBuild.value_label(value, &"PrintNumeralLabel")
	shown.add_theme_font_size_override(&"font_size", UiStyle.SIZE_TITLE)
	column.add_child(shown)
	return column


static func _empty_note(key: String) -> Control:
	var note: Label = UiBuild.label(key, &"PrintLabel")
	note.modulate.a = 0.55
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return note


static func _slot_frame() -> PanelContainer:
	var slot: PanelContainer = PanelContainer.new()
	slot.custom_minimum_size = Vector2(250.0, 150.0)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(UiStyle.PRINT, 0.04)
	style.border_color = UiStyle.PRINT_RULE
	style.set_border_width_all(1)
	style.set_content_margin_all(14.0)
	slot.add_theme_stylebox_override(&"panel", style)
	return slot


static func _approval_box(approved: bool) -> Control:
	var box: PanelContainer = PanelContainer.new()
	box.custom_minimum_size = Vector2(120.0, 120.0)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = UiStyle.PRINT
	style.set_border_width_all(1)
	style.border_width_top = 0
	style.content_margin_top = 0.0
	box.add_theme_stylebox_override(&"panel", style)
	var column: VBoxContainer = UiBuild.vbox(0)
	box.add_child(column)
	var head: PanelContainer = UiBuild.tag("hud.papers.approval", UiStyle.PRINT)
	var caption: Label = head.get_child(0) as Label
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(head)
	var holder: CenterContainer = CenterContainer.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(holder)
	if approved:
		var stamp: InkStamp = InkStamp.new()
		stamp.text = "hud.papers.approved"
		stamp.stamp_size = Vector2(78.0, 78.0)
		stamp.tilt_degrees = -10.0
		holder.add_child(stamp)
	return box
