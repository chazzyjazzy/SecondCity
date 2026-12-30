/datum/mind
	/// identifies this character's blood bonds between rounds
	var/blood_bond_id
	/// weakref to the body this character joined with, original_character gets cleared by shapeshifting
	var/datum/weakref/blood_bond_body
	/// name this character joined with
	var/blood_bond_name

/datum/preferences
	/// identifies this character's blood bonds between rounds, null until they first join a round
	var/blood_bond_id
	/// names of the sire and childer this character hasnt met yet -> BLOOD_RELATIVE_SIRE or BLOOD_RELATIVE_CHILDE
	var/list/blood_relatives = list()

/// the saved slot of a character in the round, the player could have a different one selected by now
/datum/preferences/proc/get_blood_bond_slot(character_id, slot)
	var/list/save_data = savefile.get_entry("character[slot]")
	if(islist(save_data) && save_data["blood_bond_id"] == character_id)
		return save_data

/datum/preferences/proc/get_blood_relatives(character_id, slot)
	if(blood_bond_id == character_id)
		return blood_relatives
	return SANITIZE_LIST(get_blood_bond_slot(character_id, slot)?["blood_relatives"])

/datum/preferences/proc/remove_blood_relative(character_id, slot, relative_name)
	if(blood_bond_id == character_id)
		blood_relatives -= relative_name
	var/list/save_data = get_blood_bond_slot(character_id, slot)
	if(islist(save_data?["blood_relatives"]))
		save_data["blood_relatives"] -= relative_name
	savefile.save()

/datum/preference_middleware/blood_bonds
	action_delegations = list(
		"cancel_blood_bond" = PROC_REF(cancel_blood_bond),
		"add_blood_relative" = PROC_REF(add_blood_relative),
		"remove_blood_relative" = PROC_REF(remove_blood_relative),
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
	var/list/blood_relatives = list()
	for(var/relative_name in preferences.blood_relatives)
		blood_relatives += list(list(
			"name" = relative_name,
			"role" = preferences.blood_relatives[relative_name],
		))
	return list(
		"blood_bonds" = blood_bonds,
		"blood_relatives" = blood_relatives,
		"can_add_sire" = can_add_sire(),
	)

/datum/preference_middleware/blood_bonds/proc/can_add_sire()
	if(SSblood_bonds.has_sire(preferences.blood_bond_id))
		return FALSE
	for(var/relative_name in preferences.blood_relatives)
		if(preferences.blood_relatives[relative_name] == BLOOD_RELATIVE_SIRE)
			return FALSE
	return TRUE

/datum/preference_middleware/blood_bonds/proc/add_blood_relative(list/params, mob/user)
	var/role = params["role"]
	if(role != BLOOD_RELATIVE_SIRE && role != BLOOD_RELATIVE_CHILDE)
		return FALSE
	if(!ispath(preferences.read_preference(/datum/preference/choiced/splats), /datum/splat/vampire/kindred))
		return FALSE
	if(role == BLOOD_RELATIVE_SIRE && !can_add_sire())
		return FALSE
	if(length(preferences.blood_relatives) >= MAX_BLOOD_RELATIVES)
		to_chat(user, span_warning("You can't have more than [MAX_BLOOD_RELATIVES] names waiting."))
		return FALSE
	var/relative_name = reject_bad_name(params["name"])
	if(!relative_name)
		to_chat(user, span_warning("That isn't a valid name."))
		return FALSE
	if(LOWER_TEXT(relative_name) == LOWER_TEXT(preferences.read_preference(/datum/preference/name/real_name)))
		to_chat(user, span_warning("You can't add yourself."))
		return FALSE
	for(var/other_name in preferences.blood_relatives)
		if(LOWER_TEXT(other_name) == LOWER_TEXT(relative_name))
			to_chat(user, span_warning("You already added [relative_name]."))
			return FALSE
	preferences.blood_relatives[relative_name] = role
	return TRUE

/datum/preference_middleware/blood_bonds/proc/remove_blood_relative(list/params, mob/user)
	if(!(params["name"] in preferences.blood_relatives))
		return FALSE
	preferences.blood_relatives -= params["name"]
	return TRUE

/datum/preference_middleware/blood_bonds/proc/cancel_blood_bond(list/params, mob/user)
	for(var/datum/blood_bond/bond as anything in SSblood_bonds.get_bonds(preferences.blood_bond_id))
		if(REF(bond) != params["key"])
			continue
		SSblood_bonds.cancel_bond(bond, preferences.blood_bond_id, user)
		return TRUE
	return FALSE
