#define BLOOD_BONDS_FILE "data/blood_bonds.json"

/// keeps track of blood bonds and embraces between characters, and saves them between rounds
SUBSYSTEM_DEF(blood_bonds)
	name = "Blood Bonds"
	ss_flags = SS_NO_FIRE

	/// every /datum/blood_bond
	var/list/datum/blood_bond/bonds = list()
	/// blood bond id -> weakref to the mind of every character that joined this round
	var/list/characters = list()
	/// popups that havent been answered yet
	var/list/pending_popups = list()
	var/datum/json_database/database

/datum/controller/subsystem/blood_bonds/Initialize()
	database = new(BLOOD_BONDS_FILE)
	for(var/list/saved_bond as anything in database.get())
		load_bond(saved_bond)
	RegisterSignal(SSdcs, COMSIG_GLOB_CREWMEMBER_JOINED, PROC_REF(on_crewmember_joined))
	return SS_INIT_SUCCESS

/datum/controller/subsystem/blood_bonds/proc/load_bond(list/saved_bond)
	if(!islist(saved_bond) || !saved_bond["superior_id"] || !saved_bond["inferior_id"])
		return
	var/datum/blood_bond/bond = new(saved_bond["kind"], saved_bond["superior_id"], saved_bond["superior_name"], saved_bond["inferior_id"], saved_bond["inferior_name"])
	bond.level = saved_bond["level"]
	bond.rounds_left = saved_bond["rounds_left"]
	bond.persistent = TRUE
	bonds += bond

/datum/controller/subsystem/blood_bonds/proc/queue_save()
	addtimer(CALLBACK(src, PROC_REF(save_bonds)), 1 SECONDS, TIMER_UNIQUE)

/datum/controller/subsystem/blood_bonds/proc/save_bonds()
	if(!database)
		return
	var/list/saved_bonds = list()
	for(var/datum/blood_bond/bond as anything in bonds)
		if(bond.persistent)
			saved_bonds += list(bond.serialize())
	database.replace(saved_bonds)

/datum/controller/subsystem/blood_bonds/proc/get_character_mind(character_id)
	var/datum/weakref/mind_ref = characters[character_id]
	return mind_ref?.resolve()

/// the body a character joined the round with
/datum/controller/subsystem/blood_bonds/proc/get_character(character_id)
	var/datum/mind/character_mind = get_character_mind(character_id)
	return character_mind?.blood_bond_body?.resolve()

/// the blood bond id of a mob, only if its the character they joined with
/datum/controller/subsystem/blood_bonds/proc/get_character_id(mob/living/character)
	if(!character?.mind?.blood_bond_id || get_character(character.mind.blood_bond_id) != character)
		return null
	return character.mind.blood_bond_id

/datum/controller/subsystem/blood_bonds/proc/get_bond(kind, superior_id, inferior_id)
	RETURN_TYPE(/datum/blood_bond)
	for(var/datum/blood_bond/bond as anything in bonds)
		if(bond.kind == kind && bond.superior_id == superior_id && bond.inferior_id == inferior_id)
			return bond

/datum/controller/subsystem/blood_bonds/proc/get_bonds(character_id)
	. = list()
	for(var/datum/blood_bond/bond as anything in bonds)
		if(bond.involves(character_id))
			. += bond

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
	link_relatives(character)

/datum/controller/subsystem/blood_bonds/proc/add_character(mob/living/carbon/human/character, character_id)
	character.mind.blood_bond_id = character_id
	character.mind.blood_bond_body = WEAKREF(character)
	character.mind.blood_bond_name = character.real_name
	characters[character_id] = WEAKREF(character.mind)
	RegisterSignal(character, COMSIG_ATOM_EXAMINE, PROC_REF(on_examine), override = TRUE)

	var/list/character_bonds = get_bonds(character_id)
	for(var/datum/blood_bond/bond as anything in character_bonds)
		if(bond.superior_id == character_id)
			bond.superior_name = character.real_name
		else
			bond.inferior_name = character.real_name
		activate_bond(bond)
	if(length(character_bonds))
		queue_save()

/// called when the round ends, takes a round off every bond whose thrall played without their regnant
/datum/controller/subsystem/blood_bonds/proc/count_round()
	if(!GLOB.canon_event)
		return
	for(var/datum/blood_bond/bond as anything in bonds.Copy())
		if(!bond.persistent || bond.raised_this_round || isnull(bond.rounds_left))
			continue
		if(!characters[bond.inferior_id] || characters[bond.superior_id])
			continue
		bond.rounds_left--
		if(bond.rounds_left <= 0)
			weaken_bond(bond)
	queue_save()

/// drops a bond by a level, or removes it if it was already at level 1
/datum/controller/subsystem/blood_bonds/proc/weaken_bond(datum/blood_bond/bond)
	var/mob/living/thrall = get_character(bond.inferior_id)
	if(bond.level <= 1)
		log_game("[bond.describe()] has faded.")
		if(thrall)
			to_chat(thrall, span_cult("Your [bond.get_kind_name()] to [bond.superior_name] has faded."))
		remove_bond(bond)
		return
	bond.set_level(bond.level - 1)
	activate_bond(bond)
	log_game("[bond.describe()] has weakened.")
	if(thrall)
		to_chat(thrall, span_cult("Your [bond.get_kind_name()] to [bond.superior_name] has weakened to level [bond.level]."))

/datum/controller/subsystem/blood_bonds/proc/activate_bond(datum/blood_bond/bond)
	bond.update_huds()
	if(bond.kind == BLOOD_BOND_REGNANT)
		update_status_effect(bond.inferior_id)
	else if(bond.kind == BLOOD_BOND_EMBRACE)
		get_bond(BLOOD_BOND_REGNANT, bond.superior_id, bond.inferior_id)?.update_huds()

/// points a thrall's blood bond status at whichever regnant in the round theyre bound to the most
/datum/controller/subsystem/blood_bonds/proc/update_status_effect(thrall_id)
	var/mob/living/thrall = get_character(thrall_id)
	if(!thrall)
		return
	var/datum/status_effect/blood_bond/bond_effect = thrall.has_status_effect(/datum/status_effect/blood_bond)
	var/mob/living/strongest_regnant
	var/strongest_level = 0
	for(var/datum/blood_bond/bond as anything in get_bonds(thrall_id))
		if(bond.kind != BLOOD_BOND_REGNANT || bond.inferior_id != thrall_id)
			continue
		var/mob/living/regnant = get_character(bond.superior_id)
		if(!regnant || bond.level < strongest_level)
			continue
		if(bond.level == strongest_level && bond_effect?.regnant_name != regnant)
			continue
		strongest_regnant = regnant
		strongest_level = bond.level
	if(!strongest_regnant || bond_effect?.regnant_name == strongest_regnant)
		return
	thrall.remove_status_effect(/datum/status_effect/blood_bond)
	thrall.apply_status_effect(/datum/status_effect/blood_bond, strongest_regnant)

/datum/controller/subsystem/blood_bonds/proc/remove_bond(datum/blood_bond/bond)
	bonds -= bond
	if(bond.kind == BLOOD_BOND_REGNANT)
		var/mob/living/thrall = get_character(bond.inferior_id)
		var/datum/status_effect/blood_bond/bond_effect = thrall?.has_status_effect(/datum/status_effect/blood_bond)
		if(bond_effect && bond_effect.regnant_name == get_character(bond.superior_id))
			thrall.remove_status_effect(/datum/status_effect/blood_bond)
		update_status_effect(bond.inferior_id)
	else if(bond.kind == BLOOD_BOND_EMBRACE)
		get_bond(BLOOD_BOND_REGNANT, bond.superior_id, bond.inferior_id)?.update_huds()
	if(bond.persistent)
		queue_save()
	qdel(bond)

/// if something that happened between two characters should be saved between rounds
/datum/controller/subsystem/blood_bonds/proc/is_canon(mob/living/first, mob/living/second)
	return GLOB.canon_event && !HAS_TRAIT(first, TRAIT_NO_CANON) && !HAS_TRAIT(second, TRAIT_NO_CANON)

/// the name of who a thrall is fully bound to, if its someone other than this regnant
/datum/controller/subsystem/blood_bonds/proc/get_other_regnant(mob/living/thrall, mob/living/regnant)
	var/thrall_id = get_character_id(thrall)
	var/regnant_id = get_character_id(regnant)
	for(var/datum/blood_bond/bond as anything in get_bonds(thrall_id))
		if(bond.kind == BLOOD_BOND_REGNANT && bond.inferior_id == thrall_id && bond.superior_id != regnant_id && bond.level >= BLOOD_BOND_MAX_LEVEL)
			return bond.superior_name

/// how strongly a thrall is blood bound to a regnant, 0 if they arent
/datum/controller/subsystem/blood_bonds/proc/get_bond_level(mob/living/thrall, mob/living/regnant)
	var/thrall_id = get_character_id(thrall)
	var/regnant_id = get_character_id(regnant)
	if(!thrall_id || !regnant_id)
		return 0
	return get_bond(BLOOD_BOND_REGNANT, regnant_id, thrall_id)?.level || 0

/// V20 p. 287, social rolls against a thrall are easier from the second drink on
/datum/controller/subsystem/blood_bonds/proc/get_social_modifier(mob/living/thrall, mob/living/regnant, list/stats)
	if(get_bond_level(thrall, regnant) < 2)
		return 0
	return ((STAT_CHARISMA in stats) || (STAT_MANIPULATION in stats) || (STAT_APPEARANCE in stats)) ? -1 : 0

/// the name of the regnant a thrall is bound to the most
/datum/controller/subsystem/blood_bonds/proc/get_strongest_regnant_name(mob/living/thrall)
	var/thrall_id = get_character_id(thrall)
	var/strongest_level = 0
	for(var/datum/blood_bond/bond as anything in get_bonds(thrall_id))
		if(bond.kind == BLOOD_BOND_REGNANT && bond.inferior_id == thrall_id && bond.level > strongest_level)
			strongest_level = bond.level
			. = bond.superior_name

/// called every time a thrall drinks from a regnant, raises the bond by a level once per round. the thrall has to confirm being fully bound
/datum/controller/subsystem/blood_bonds/proc/strengthen_bond(mob/living/thrall, mob/living/regnant, kind = BLOOD_BOND_REGNANT, confirmed = FALSE)
	var/thrall_id = get_character_id(thrall)
	var/regnant_id = get_character_id(regnant)
	if(!thrall_id || !regnant_id || thrall_id == regnant_id || HAS_TRAIT(regnant, TRAIT_DEFICIENT_VITAE))
		return FALSE
	if(HAS_TRAIT(thrall, TRAIT_UNBONDABLE) || HAS_TRAIT(thrall, TRAIT_MERIT_UNTAMABLE))
		return FALSE

	if(kind == BLOOD_BOND_REGNANT && get_other_regnant(thrall, regnant))
		return FALSE

	var/canon = is_canon(thrall, regnant)
	var/datum/blood_bond/bond = get_bond(kind, regnant_id, thrall_id)
	if(bond?.persistent && !canon)
		return FALSE
	if(!bond)
		bond = new(kind, regnant_id, regnant.real_name, thrall_id, thrall.real_name)
		bonds += bond
	bond.persistent = canon
	if(bond.persistent)
		queue_save()
	if(bond.level >= BLOOD_BOND_MAX_LEVEL)
		return FALSE
	if(bond.raised_this_round)
		to_chat(thrall, span_cult("Your [bond.get_kind_name()] to [regnant.real_name] can't get any stronger this round."))
		return FALSE

	var/new_level = bond.level + 1
	if(kind == BLOOD_BOND_REGNANT && HAS_TRAIT(thrall, TRAIT_EASILY_BONDED))
		new_level = max(new_level, 2)
	var/fully_bound = (kind == BLOOD_BOND_REGNANT && new_level >= BLOOD_BOND_MAX_LEVEL)
	if(fully_bound && !confirmed)
		bond.set_level(bond.level)
		INVOKE_ASYNC(src, PROC_REF(ask_full_bond), thrall_id, regnant_id)
		return FALSE

	bond.raised_this_round = TRUE
	bond.set_level(new_level)
	activate_bond(bond)
	if(fully_bound)
		clear_weaker_bonds(bond)
	log_game("[key_name(thrall)] drank from [key_name(regnant)]: [bond.describe()][bond.persistent ? "" : " (not saved, not canon)"].")
	to_chat(thrall, span_cult("Your [bond.get_kind_name()] to [regnant.real_name] is now level [bond.level]. [isnull(bond.rounds_left) ? "It will never fade." : "It will weaken after [bond.rounds_left] rounds without them."]"))
	to_chat(regnant, span_cult("[thrall.real_name]'s [bond.get_kind_name()] to you is now level [bond.level]."))
	return TRUE

/// asks a thrall if they accept being fully bound
/datum/controller/subsystem/blood_bonds/proc/ask_full_bond(thrall_id, regnant_id)
	var/popup_key = "full-[thrall_id]-[regnant_id]"
	if(popup_key in pending_popups)
		return
	pending_popups += popup_key
	var/datum/mind/regnant_mind = get_character_mind(regnant_id)
	var/response = tgui_alert(get_character(thrall_id), "This drink will fully bind you to [regnant_mind.blood_bond_name]. A full blood bond never fades, clears your blood bonds to anyone else, and stops anyone else from binding you. Do you accept it?", "Blood Bond", list("Yes", "No"), 2 MINUTES, FALSE)
	pending_popups -= popup_key
	if(response)
		answer_full_bond(thrall_id, regnant_id, response == "Yes")

/datum/controller/subsystem/blood_bonds/proc/answer_full_bond(thrall_id, regnant_id, accepted)
	var/mob/living/thrall = get_character(thrall_id)
	var/mob/living/regnant = get_character(regnant_id)
	var/datum/blood_bond/bond = get_bond(BLOOD_BOND_REGNANT, regnant_id, thrall_id)
	// either of them could have left, or the bond could be gone by now
	if(!thrall || !regnant || !bond || bond.raised_this_round)
		return
	if(accepted)
		strengthen_bond(thrall, regnant, confirmed = TRUE)
		return
	bond.raised_this_round = TRUE
	to_chat(thrall, span_cult("You resist being fully bound to [bond.superior_name]."))
	log_game("[key_name(thrall)] refused to be fully bound to [key_name(regnant)].")

/// a full blood bond wipes away every weaker one, saved bonds are only removed if its canon
/datum/controller/subsystem/blood_bonds/proc/clear_weaker_bonds(datum/blood_bond/full_bond)
	for(var/datum/blood_bond/bond as anything in get_bonds(full_bond.inferior_id))
		if(bond == full_bond || bond.kind != BLOOD_BOND_REGNANT || bond.inferior_id != full_bond.inferior_id)
			continue
		if(bond.persistent && !full_bond.persistent)
			continue
		log_game("[bond.describe()] was cleared by a full blood bond to [full_bond.superior_name].")
		remove_bond(bond)

/// called when someone gets embraced, only lasts for the round until the childe chooses to stay kindred
/datum/controller/subsystem/blood_bonds/proc/add_embrace(mob/living/childe, mob/living/sire)
	var/childe_id = get_character_id(childe)
	var/sire_id = get_character_id(sire)
	if(!childe_id || !sire_id || childe_id == sire_id || get_bond(BLOOD_BOND_EMBRACE, sire_id, childe_id))
		return
	var/datum/blood_bond/bond = new(BLOOD_BOND_EMBRACE, sire_id, sire.real_name, childe_id, childe.real_name)
	bonds += bond
	activate_bond(bond)

/datum/controller/subsystem/blood_bonds/proc/has_sire(character_id)
	for(var/datum/blood_bond/bond as anything in get_bonds(character_id))
		if(bond.kind == BLOOD_BOND_EMBRACE && bond.inferior_id == character_id)
			return TRUE
	return FALSE

/// checks the sire and childer names players entered in character setup against everyone else in the round
/datum/controller/subsystem/blood_bonds/proc/link_relatives(mob/living/character)
	if(!get_kindred_splat(character))
		return
	for(var/other_id in characters)
		var/mob/living/other_character = get_character(other_id)
		if(!other_character || other_character == character || !get_kindred_splat(other_character) || !is_canon(character, other_character))
			continue
		link_relative(character, other_character)
		link_relative(other_character, character)

/// the sire and childer names a character in the round has waiting
/datum/controller/subsystem/blood_bonds/proc/get_relatives(mob/living/character)
	var/datum/preferences/prefs = GLOB.preferences_datums[ckey(character.mind.key)]
	return prefs?.get_blood_relatives(get_character_id(character), character.mind.original_character_slot_index)

/// how a character spelled the name of someone else, if they entered it
/datum/controller/subsystem/blood_bonds/proc/get_entered_name(mob/living/character, mob/living/relative)
	for(var/entered_name in get_relatives(character))
		if(LOWER_TEXT(entered_name) == LOWER_TEXT(relative.mind.blood_bond_name))
			return entered_name

/// adds a sire and childe bond if this character entered the name of the relative, the relative has to agree unless they entered it too
/datum/controller/subsystem/blood_bonds/proc/link_relative(mob/living/character, mob/living/relative, accepted = FALSE)
	var/character_id = get_character_id(character)
	var/relative_id = get_character_id(relative)
	if(!character_id || !relative_id)
		return
	var/slot = character.mind.original_character_slot_index
	var/datum/preferences/prefs = GLOB.preferences_datums[ckey(character.mind.key)]
	var/relative_name = get_entered_name(character, relative)
	if(!relative_name)
		return

	var/role = get_relatives(character)[relative_name]
	var/is_sire = (role == BLOOD_RELATIVE_CHILDE)
	var/mob/living/sire = is_sire ? character : relative
	var/mob/living/childe = is_sire ? relative : character
	var/sire_id = is_sire ? character_id : relative_id
	var/childe_id = is_sire ? relative_id : character_id
	var/datum/blood_bond/bond = get_bond(BLOOD_BOND_EMBRACE, sire_id, childe_id)
	if(bond)
		if(bond.persistent)
			prefs.remove_blood_relative(character_id, slot, relative_name)
		return
	if(has_sire(childe_id) || get_bond(BLOOD_BOND_EMBRACE, childe_id, sire_id))
		to_chat(character, span_warning("[relative_name] couldn't be added as your [is_sire ? "childe, they already have a sire" : "sire"]."))
		return

	if(!accepted)
		var/own_name = get_entered_name(relative, character)
		if(!own_name || get_relatives(relative)[own_name] == role)
			INVOKE_ASYNC(src, PROC_REF(ask_relative), character_id, relative_id, role)
			return

	bond = new(BLOOD_BOND_EMBRACE, sire_id, sire.mind.blood_bond_name, childe_id, childe.mind.blood_bond_name)
	bond.persistent = TRUE
	bonds += bond
	activate_bond(bond)
	queue_save()
	prefs.remove_blood_relative(character_id, slot, relative_name)
	to_chat(sire, span_cult("[bond.inferior_name] has been added as your childe."))
	to_chat(childe, span_cult("[bond.superior_name] has been added as your sire."))
	message_admins("[key_name_admin(character)] added the [html_encode(bond.describe())] from character setup.")
	log_game("[key_name(character)] added the [bond.describe()] from character setup.")

/// asks someone if they agree to being the sire or childe of the character that entered their name
/datum/controller/subsystem/blood_bonds/proc/ask_relative(character_id, relative_id, role)
	var/popup_key = "[character_id]-[relative_id]"
	if(popup_key in pending_popups)
		return
	pending_popups += popup_key
	var/datum/mind/character_mind = get_character_mind(character_id)
	var/response = tgui_alert(get_character(relative_id), "[character_mind.blood_bond_name] wants to add you as their [role]. This is saved between rounds. Do you agree?", "Sire and Childe", list("Yes", "No"), 2 MINUTES, FALSE)
	pending_popups -= popup_key
	// if they closed it, theyll be asked again next time
	if(response)
		answer_relative(character_id, relative_id, role, response == "Yes")

/datum/controller/subsystem/blood_bonds/proc/answer_relative(character_id, relative_id, role, accepted)
	var/mob/living/character = get_character(character_id)
	var/mob/living/relative = get_character(relative_id)
	// either of them could have left or changed while the popup was open
	if(!get_character_id(character) || !get_character_id(relative))
		return
	var/relative_name = get_entered_name(character, relative)
	if(!relative_name || get_relatives(character)[relative_name] != role)
		return
	if(accepted)
		if(get_kindred_splat(character) && get_kindred_splat(relative) && is_canon(character, relative))
			link_relative(character, relative, accepted = TRUE)
		return
	var/datum/preferences/prefs = GLOB.preferences_datums[ckey(character.mind.key)]
	prefs.remove_blood_relative(character_id, character.mind.original_character_slot_index, relative_name)
	to_chat(character, span_warning("[relative_name] didn't agree to be your [role]."))
	log_game("[key_name(relative)] declined to be the [role] of [key_name(character)].")

/// saves the embrace of a childe that chose to stay kindred, replacing any older sire
/datum/controller/subsystem/blood_bonds/proc/save_embrace(mob/living/childe)
	var/childe_id = get_character_id(childe)
	var/datum/blood_bond/bond
	for(var/datum/blood_bond/new_bond as anything in get_bonds(childe_id))
		if(new_bond.kind == BLOOD_BOND_EMBRACE && new_bond.inferior_id == childe_id && !new_bond.persistent)
			bond = new_bond
	// the sire might have left the round by now
	if(!bond || !is_canon(childe, get_character(bond.superior_id) || childe))
		return
	for(var/datum/blood_bond/old_bond as anything in get_bonds(bond.inferior_id))
		if(old_bond != bond && old_bond.kind == BLOOD_BOND_EMBRACE && old_bond.inferior_id == bond.inferior_id)
			remove_bond(old_bond)
	bond.persistent = TRUE
	queue_save()

/// removes every blood bond a thrall has to someone else, vaulderie bonds are kept. saved bonds are only removed if its canon
/datum/controller/subsystem/blood_bonds/proc/break_bonds(mob/living/thrall, reason)
	var/thrall_id = get_character_id(thrall)
	var/canon = is_canon(thrall, thrall)
	for(var/datum/blood_bond/bond as anything in get_bonds(thrall_id))
		if(bond.kind != BLOOD_BOND_REGNANT || bond.inferior_id != thrall_id || (bond.persistent && !canon))
			continue
		log_game("[bond.describe()] was broken by [reason].")
		remove_bond(bond)
	thrall.remove_status_effect(/datum/status_effect/blood_bond)
	update_status_effect(thrall_id)

/// called when a player ends one of their bonds in character setup
/datum/controller/subsystem/blood_bonds/proc/cancel_bond(datum/blood_bond/bond, character_id, mob/user)
	var/cancelled_as
	if(bond.kind == BLOOD_BOND_EMBRACE)
		cancelled_as = (character_id == bond.superior_id) ? "sire" : "childe"
	else
		cancelled_as = (character_id == bond.superior_id) ? "regnant" : "thrall"
	message_admins("[key_name_admin(user)] cancelled the [html_encode(bond.describe())] as the [cancelled_as].")
	log_game("[key_name(user)] cancelled the [bond.describe()] as the [cancelled_as].")

	var/other_id = (character_id == bond.superior_id) ? bond.inferior_id : bond.superior_id
	var/own_name = (character_id == bond.superior_id) ? bond.superior_name : bond.inferior_name
	var/mob/living/other_character = get_character(other_id)
	if(other_character)
		to_chat(other_character, span_notice("Your [bond.get_kind_name()] with [own_name] has been cancelled."))
	remove_bond(bond)

/// called when a player deletes a character
/datum/controller/subsystem/blood_bonds/proc/on_character_deleted(datum/preferences/prefs)
	for(var/datum/blood_bond/bond as anything in get_bonds(prefs.blood_bond_id))
		cancel_bond(bond, prefs.blood_bond_id, prefs.parent?.mob)
	// if theyre still in the round, stop them from making new bonds
	var/datum/mind/character_mind = get_character_mind(prefs.blood_bond_id)
	if(character_mind)
		character_mind.blood_bond_id = null
		characters -= prefs.blood_bond_id

/datum/controller/subsystem/blood_bonds/proc/on_examine(mob/living/source, mob/living/user, list/examine_list)
	SIGNAL_HANDLER
	var/target_id = source.mind?.blood_bond_id
	var/viewer_id = user.mind?.blood_bond_id
	if(!isliving(user) || !target_id || !viewer_id || target_id == viewer_id)
		return
	for(var/datum/blood_bond/bond as anything in get_bonds(viewer_id))
		if(bond.involves(target_id))
			examine_list += span_cult(bond.get_examine_text(source, viewer_id))

#undef BLOOD_BONDS_FILE
