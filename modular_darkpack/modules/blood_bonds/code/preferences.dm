/datum/mind
	/// identifies this character's blood bonds between rounds
	var/blood_bond_id

/datum/preferences
	/// identifies this character's blood bonds between rounds, null until they first join a round
	var/blood_bond_id

/datum/preference_middleware/blood_bonds
	action_delegations = list(
		"cancel_blood_tie" = PROC_REF(cancel_blood_tie),
	)

/datum/preference_middleware/blood_bonds/get_ui_data(mob/user)
	var/list/blood_ties = list()
	var/character_id = preferences.blood_bond_id
	for(var/datum/blood_tie/tie as anything in SSblood_bonds.get_ties(character_id))
		var/is_superior = (tie.superior_id == character_id)
		var/other_role
		if(tie.kind == BLOOD_TIE_EMBRACE)
			other_role = is_superior ? "Childe" : "Sire"
		else
			other_role = is_superior ? "Thrall" : "Regnant"
		blood_ties += list(list(
			"key" = tie.get_key(),
			"other_name" = is_superior ? tie.inferior_name : tie.superior_name,
			"other_role" = other_role,
			"level" = tie.level,
			"rounds_left" = tie.rounds_left,
			"saved" = tie.persistent,
		))
	return list("blood_ties" = blood_ties)

/datum/preference_middleware/blood_bonds/proc/cancel_blood_tie(list/params, mob/user)
	for(var/datum/blood_tie/tie as anything in SSblood_bonds.get_ties(preferences.blood_bond_id))
		if(tie.get_key() != params["key"])
			continue
		SSblood_bonds.cancel_tie(tie, preferences.blood_bond_id, user)
		return TRUE
	return FALSE
