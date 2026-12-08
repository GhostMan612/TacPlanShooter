# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MissionPrepFlow
extends Control


enum Stage { BRIEFING, INTEL, ROSTER, KIT, TEAM, PLANNING }


var stage: int = int(Stage.BRIEFING)
var breadcrumb: Array[StringName] = [
	&"Briefing", &"Intel", &"Roster", &"Kit", &"Team", &"Planning",
]
# Contract renewals due at this prep screen (REA wave 2, item 10 — JA2
# §C3, READ-ONLY / IDEA-LEVEL). The flow owns the prompt state, not the
# UI: collect_renewals() pulls the due list from the save at the ROSTER
# stage, answer_renewal() records one decision per operative (renew, with
# an optional equipment ask, or refuse), and apply_renewals() commits the
# decisions to the save — refusal removes the operative from the roster.
# Unanswered renewals stay pending, so the flow can re-ask. The actual
# renewal dialog UI is a follow-up; this is the decision state it drives.
var renewal_due: Array[int] = []
var renewal_decisions := {}


func collect_renewals(save: ProgressionSave) -> Array[int]:
	renewal_due.clear()
	renewal_decisions.clear()
	for op_id in save.renewals_due():
		renewal_due.append(op_id)
	return renewal_due.duplicate()


func answer_renewal(op_id: int, renew: bool, equipment_ask: StringName = &"") -> bool:
	if not renewal_due.has(op_id):
		return false
	renewal_decisions[op_id] = {"renewed": renew, "equipment_ask": String(equipment_ask)}
	return true


func apply_renewals(save: ProgressionSave) -> Dictionary:
	var renewed: Array[int] = []
	var removed: Array[int] = []
	for op_id in renewal_due:
		if not renewal_decisions.has(op_id):
			continue
		var decision: Dictionary = renewal_decisions[op_id]
		if bool(decision.get("renewed", false)):
			var ask := StringName(String(decision.get("equipment_ask", "")))
			if save.renew_contract(op_id, ProgressionSave.DEFAULT_CONTRACT_MISSIONS, ask):
				renewed.append(op_id)
		else:
			if save.refuse_renewal(op_id):
				removed.append(op_id)
	for op_id in renewed:
		renewal_due.erase(op_id)
	for op_id in removed:
		renewal_due.erase(op_id)
	renewal_decisions.clear()
	return {"renewed": renewed, "removed": removed}


func advance() -> void:
	stage = int(Stage.PLANNING) if stage >= int(Stage.PLANNING) - 1 else stage + 1


func retreat() -> void:
	stage = 0 if stage <= 0 else stage - 1


func stage_name() -> StringName:
	if stage < 0 or stage >= breadcrumb.size():
		return &"Briefing"
	return breadcrumb[stage]
