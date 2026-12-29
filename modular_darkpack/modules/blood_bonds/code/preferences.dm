/datum/mind
	/// identifies this character's blood bonds between rounds
	var/blood_bond_id
	/// weakref to the body this character joined with, original_character gets cleared by shapeshifting
	var/datum/weakref/blood_bond_body

/datum/preferences
	/// identifies this character's blood bonds between rounds, null until they first join a round
	var/blood_bond_id

/datum/preference_middleware/blood_bonds
	action_delegations = list(
		"cancel_blood_bond" = PROC_REF(cancel_blood_bond),
	)

/datum/preference_middleware/blood_bonds/get_ui_data(mob/user)
	var/list/blood_bonds = list()
	var/character_id = preferences.blood_bond_id
	for(var/datum/blood_bond/bond as anything in SSblood_bonds.get_bonds(character_id))
		var/is_superior = (bond.superior_id == character_id)
		var/other_role
		switch(bond.kind)
			if(BLOOD_BOND_EMBRACE)
				other_role = is_superior ? "Childe" : "Sire"
			if(BLOOD_BOND_VAULDERIE)
				other_role = is_superior ? "Vaulderie (bound to you)" : "Vaulderie (you're bound)"
			else
				other_role = is_superior ? "Thrall" : "Regnant"
		blood_bonds += list(list(
			"key" = REF(bond),
			"other_name" = is_superior ? bond.inferior_name : bond.superior_name,
			"other_role" = other_role,
			"level" = bond.level,
			"rounds_left" = bond.rounds_left,
			"saved" = bond.persistent,
		))
	return list("blood_bonds" = blood_bonds)

/datum/preference_middleware/blood_bonds/proc/cancel_blood_bond(list/params, mob/user)
	for(var/datum/blood_bond/bond as anything in SSblood_bonds.get_bonds(preferences.blood_bond_id))
		if(REF(bond) != params["key"])
			continue
		SSblood_bonds.cancel_bond(bond, preferences.blood_bond_id, user)
		return TRUE
	return FALSE
