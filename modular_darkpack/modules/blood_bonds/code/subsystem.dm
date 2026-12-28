#define BLOOD_BONDS_FILE "data/blood_bonds.json"

/// keeps track of blood bonds and embraces between characters, and saves them between rounds
SUBSYSTEM_DEF(blood_bonds)
	name = "Blood Bonds"
	ss_flags = SS_NO_FIRE

	/// every /datum/blood_tie
	var/list/datum/blood_tie/ties = list()
	/// blood bond id -> weakref to the mind of every character that joined this round
	var/list/characters = list()
	var/datum/json_database/database

/datum/controller/subsystem/blood_bonds/Initialize()
	database = new(BLOOD_BONDS_FILE)
	for(var/list/saved_tie as anything in database.get())
		load_tie(saved_tie)
	RegisterSignal(SSdcs, COMSIG_GLOB_CREWMEMBER_JOINED, PROC_REF(on_crewmember_joined))
	return SS_INIT_SUCCESS

/datum/controller/subsystem/blood_bonds/proc/load_tie(list/saved_tie)
	if(!islist(saved_tie) || !saved_tie["superior_id"] || !saved_tie["inferior_id"])
		return
	var/datum/blood_tie/tie = new(saved_tie["kind"], saved_tie["superior_id"], saved_tie["superior_name"], saved_tie["inferior_id"], saved_tie["inferior_name"])
	tie.level = saved_tie["level"]
	tie.rounds_left = saved_tie["rounds_left"]
	tie.persistent = TRUE
	ties += tie

/datum/controller/subsystem/blood_bonds/proc/queue_save()
	addtimer(CALLBACK(src, PROC_REF(save_ties)), 1 SECONDS, TIMER_UNIQUE)

/datum/controller/subsystem/blood_bonds/proc/save_ties()
	if(!database)
		return
	var/list/saved_ties = list()
	for(var/datum/blood_tie/tie as anything in ties)
		if(tie.persistent)
			saved_ties += list(tie.serialize())
	database.replace(saved_ties)

/// the body a character joined the round with
/datum/controller/subsystem/blood_bonds/proc/get_character(character_id)
	var/datum/weakref/mind_ref = characters[character_id]
	var/datum/mind/character_mind = mind_ref?.resolve()
	return character_mind?.original_character?.resolve()

/// the blood bond id of a mob, only if its the character they joined with
/datum/controller/subsystem/blood_bonds/proc/get_character_id(mob/living/character)
	if(!character?.mind?.blood_bond_id || get_character(character.mind.blood_bond_id) != character)
		return null
	return character.mind.blood_bond_id

/datum/controller/subsystem/blood_bonds/proc/get_tie(kind, superior_id, inferior_id)
	for(var/datum/blood_tie/tie as anything in ties)
		if(tie.kind == kind && tie.superior_id == superior_id && tie.inferior_id == inferior_id)
			return tie

/datum/controller/subsystem/blood_bonds/proc/get_ties(character_id)
	. = list()
	for(var/datum/blood_tie/tie as anything in ties)
		if(tie.involves(character_id))
			. += tie

/datum/controller/subsystem/blood_bonds/proc/on_crewmember_joined(datum/source, mob/living/character, rank)
	SIGNAL_HANDLER
	if(!ishuman(character) || !character.mind)
		return
	var/datum/preferences/prefs = character.client?.prefs
	if(!prefs || prefs.default_slot != character.mind.original_character_slot_index)
		return
	if(!prefs.blood_bond_id)
		prefs.blood_bond_id = "[character.ckey]-[prefs.default_slot]-[time2text(world.realtime, "YYYYMMDDhhmmss", NO_TIMEZONE)]"
		prefs.save_character()
	add_character(character, prefs.blood_bond_id)

/datum/controller/subsystem/blood_bonds/proc/add_character(mob/living/carbon/human/character, character_id)
	character.mind.blood_bond_id = character_id
	characters[character_id] = WEAKREF(character.mind)
	RegisterSignal(character, COMSIG_ATOM_EXAMINE, PROC_REF(on_examine), override = TRUE)

	var/list/character_ties = get_ties(character_id)
	for(var/datum/blood_tie/tie as anything in character_ties)
		if(tie.superior_id == character_id)
			tie.superior_name = character.real_name
		else
			tie.inferior_name = character.real_name
			if(!count_round(tie))
				continue
		activate_tie(tie)
	if(length(character_ties))
		queue_save()

/// takes a round off a bond once its thrall joins, returns FALSE if it faded
/datum/controller/subsystem/blood_bonds/proc/count_round(datum/blood_tie/tie)
	if(tie.counted_this_round || isnull(tie.rounds_left))
		return TRUE
	tie.counted_this_round = TRUE
	if(tie.rounds_left <= 0)
		log_game("[tie.describe()] has faded.")
		remove_tie(tie)
		return FALSE
	tie.rounds_left--
	return TRUE

/datum/controller/subsystem/blood_bonds/proc/activate_tie(datum/blood_tie/tie)
	tie.update_huds()
	if(tie.kind != BLOOD_TIE_BOND)
		return
	var/mob/living/thrall = get_character(tie.inferior_id)
	var/mob/living/regnant = get_character(tie.superior_id)
	if(thrall && regnant)
		thrall.apply_status_effect(/datum/status_effect/blood_bond, regnant)

/datum/controller/subsystem/blood_bonds/proc/remove_tie(datum/blood_tie/tie)
	ties -= tie
	if(tie.kind == BLOOD_TIE_BOND)
		var/mob/living/thrall = get_character(tie.inferior_id)
		var/datum/status_effect/blood_bond/bond_effect = thrall?.has_status_effect(/datum/status_effect/blood_bond)
		if(bond_effect && bond_effect.regnant_name == get_character(tie.superior_id))
			thrall.remove_status_effect(/datum/status_effect/blood_bond)
	if(tie.persistent)
		queue_save()
	qdel(tie)

/// if something that happened between two characters should be saved between rounds
/datum/controller/subsystem/blood_bonds/proc/is_canon(mob/living/first, mob/living/second)
	return GLOB.canon_event && !HAS_TRAIT(first, TRAIT_NO_CANON) && !HAS_TRAIT(second, TRAIT_NO_CANON)

/// called every time a thrall drinks from a regnant, the bond only goes up one level a round
/datum/controller/subsystem/blood_bonds/proc/strengthen_bond(mob/living/thrall, mob/living/regnant)
	var/thrall_id = get_character_id(thrall)
	var/regnant_id = get_character_id(regnant)
	if(!thrall_id || !regnant_id || thrall_id == regnant_id || HAS_TRAIT(regnant, TRAIT_DEFICIENT_VITAE))
		return FALSE

	for(var/datum/blood_tie/other_tie as anything in get_ties(thrall_id))
		if(other_tie.kind == BLOOD_TIE_BOND && other_tie.inferior_id == thrall_id && other_tie.superior_id != regnant_id && other_tie.level >= BLOOD_BOND_MAX_LEVEL)
			to_chat(thrall, span_warning("You're already bound to [other_tie.superior_name]. No one else's blood can bind you."))
			return FALSE

	var/canon = is_canon(thrall, regnant)
	var/datum/blood_tie/tie = get_tie(BLOOD_TIE_BOND, regnant_id, thrall_id)
	if(tie?.persistent && !canon)
		return FALSE
	if(!tie)
		tie = new(BLOOD_TIE_BOND, regnant_id, regnant.real_name, thrall_id, thrall.real_name)
		ties += tie
	tie.persistent = canon
	if(tie.strengthened_this_round)
		return FALSE

	tie.strengthened_this_round = TRUE
	tie.counted_this_round = TRUE
	tie.set_level(min(tie.level + 1, BLOOD_BOND_MAX_LEVEL))
	activate_tie(tie)
	if(tie.persistent)
		queue_save()
	log_game("[key_name(thrall)] drank from [key_name(regnant)]: [tie.describe()][tie.persistent ? "" : " (not saved, not canon)"].")
	to_chat(thrall, span_cult("Your blood bond to [regnant.real_name] is now level [tie.level]. [isnull(tie.rounds_left) ? "It will never fade." : "It will fade after [tie.rounds_left] more rounds."]"))
	to_chat(regnant, span_cult("[thrall.real_name]'s blood bond to you is now level [tie.level]."))
	return TRUE

/// called when someone gets embraced, only lasts for the round until the childe chooses to stay kindred
/datum/controller/subsystem/blood_bonds/proc/add_embrace(mob/living/childe, mob/living/sire)
	var/childe_id = get_character_id(childe)
	var/sire_id = get_character_id(sire)
	if(!childe_id || !sire_id || childe_id == sire_id || get_tie(BLOOD_TIE_EMBRACE, sire_id, childe_id))
		return
	var/datum/blood_tie/tie = new(BLOOD_TIE_EMBRACE, sire_id, sire.real_name, childe_id, childe.real_name)
	ties += tie
	activate_tie(tie)

/// saves the embrace of a childe that chose to stay kindred, replacing any older sire
/datum/controller/subsystem/blood_bonds/proc/save_embrace(mob/living/childe, mob/living/sire)
	var/datum/blood_tie/tie = get_tie(BLOOD_TIE_EMBRACE, get_character_id(sire), get_character_id(childe))
	if(!tie || !is_canon(childe, sire))
		return
	for(var/datum/blood_tie/old_tie as anything in get_ties(tie.inferior_id))
		if(old_tie != tie && old_tie.kind == BLOOD_TIE_EMBRACE && old_tie.inferior_id == tie.inferior_id)
			remove_tie(old_tie)
	tie.persistent = TRUE
	queue_save()

/// removes every bond a thrall has to someone else
/datum/controller/subsystem/blood_bonds/proc/break_bonds(mob/living/thrall, reason)
	var/thrall_id = get_character_id(thrall)
	for(var/datum/blood_tie/tie as anything in get_ties(thrall_id))
		if(tie.kind != BLOOD_TIE_BOND || tie.inferior_id != thrall_id)
			continue
		log_game("[tie.describe()] was broken by [reason].")
		remove_tie(tie)

/// called when a player ends one of their ties in character setup
/datum/controller/subsystem/blood_bonds/proc/cancel_tie(datum/blood_tie/tie, character_id, mob/user)
	var/cancelled_as
	if(tie.kind == BLOOD_TIE_EMBRACE)
		cancelled_as = (character_id == tie.superior_id) ? "sire" : "childe"
	else
		cancelled_as = (character_id == tie.superior_id) ? "regnant" : "thrall"
	message_admins("[key_name_admin(user)] cancelled the [html_encode(tie.describe())] as the [cancelled_as].")
	log_game("[key_name(user)] cancelled the [tie.describe()] as the [cancelled_as].")

	var/other_id = (character_id == tie.superior_id) ? tie.inferior_id : tie.superior_id
	var/own_name = (character_id == tie.superior_id) ? tie.superior_name : tie.inferior_name
	var/mob/living/other_character = get_character(other_id)
	if(other_character)
		to_chat(other_character, span_notice("Your [tie.kind == BLOOD_TIE_EMBRACE ? "sire and childe tie" : "blood bond"] with [own_name] has been cancelled."))
	remove_tie(tie)

/// called when a player deletes a character
/datum/controller/subsystem/blood_bonds/proc/on_character_deleted(datum/preferences/prefs)
	for(var/datum/blood_tie/tie as anything in get_ties(prefs.blood_bond_id))
		cancel_tie(tie, prefs.blood_bond_id, prefs.parent?.mob)

/datum/controller/subsystem/blood_bonds/proc/on_examine(mob/living/source, mob/living/user, list/examine_list)
	SIGNAL_HANDLER
	var/target_id = source.mind?.blood_bond_id
	var/viewer_id = user.mind?.blood_bond_id
	if(!isliving(user) || !target_id || !viewer_id || target_id == viewer_id)
		return
	for(var/datum/blood_tie/tie as anything in get_ties(viewer_id))
		if(tie.involves(target_id))
			examine_list += span_cult(tie.get_examine_text(source, viewer_id))

#undef BLOOD_BONDS_FILE
