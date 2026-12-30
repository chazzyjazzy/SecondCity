/// a blood bond, vaulderie bond or embrace between two characters
/datum/blood_bond
	/// BLOOD_BOND_REGNANT, BLOOD_BOND_VAULDERIE or BLOOD_BOND_EMBRACE
	var/kind
	/// blood bond id of the regnant or sire
	var/superior_id
	var/superior_name
	/// blood bond id of the thrall or childe
	var/inferior_id
	var/inferior_name
	/// level of the bond, unused for embraces
	var/level = 0
	/// rounds the thrall can still play before this fades, null if it never does
	var/rounds_left
	/// if this gets saved between rounds
	var/persistent = FALSE
	/// if the thrall already joined with this bond this round
	var/counted_this_round = FALSE
	/// if this already went up a level this round
	var/raised_this_round = FALSE
	/// weakrefs to the hud overlays each side sees over the other
	var/list/huds

/datum/blood_bond/New(kind, superior_id, superior_name, inferior_id, inferior_name)
	src.kind = kind
	src.superior_id = superior_id
	src.superior_name = superior_name
	src.inferior_id = inferior_id
	src.inferior_name = inferior_name

/datum/blood_bond/Destroy(force)
	clear_huds()
	return ..()

/datum/blood_bond/proc/involves(character_id)
	return character_id && (character_id == superior_id || character_id == inferior_id)

/datum/blood_bond/proc/set_level(new_level)
	level = new_level
	switch(level)
		if(1)
			rounds_left = BLOOD_BOND_ROUNDS_LEVEL_1
		if(2)
			rounds_left = BLOOD_BOND_ROUNDS_LEVEL_2
		else
			rounds_left = null

/datum/blood_bond/proc/get_kind_name()
	switch(kind)
		if(BLOOD_BOND_EMBRACE)
			return "sire and childe bond"
		if(BLOOD_BOND_VAULDERIE)
			return "Vaulderie bond"
	return "blood bond"

/// used for logs and admin messages
/datum/blood_bond/proc/describe()
	if(kind == BLOOD_BOND_EMBRACE)
		return "embrace (sire: [superior_name] \[[superior_id]\], childe: [inferior_name] \[[inferior_id]\])"
	return "level [level] [get_kind_name()] (regnant: [superior_name] \[[superior_id]\], thrall: [inferior_name] \[[inferior_id]\], [isnull(rounds_left) ? "permanent" : "[rounds_left] round\s left"])"

/datum/blood_bond/proc/serialize()
	return list(
		"kind" = kind,
		"superior_id" = superior_id,
		"superior_name" = superior_name,
		"inferior_id" = inferior_id,
		"inferior_name" = inferior_name,
		"level" = level,
		"rounds_left" = rounds_left,
	)

/datum/blood_bond/proc/clear_huds()
	for(var/datum/weakref/hud_ref as anything in huds)
		qdel(hud_ref.resolve())
	huds = null

/// shows each side an overlay over the other, if both of them are in the round
/datum/blood_bond/proc/update_huds()
	clear_huds()
	var/mob/living/carbon/human/superior = SSblood_bonds.get_character(superior_id)
	var/mob/living/carbon/human/inferior = SSblood_bonds.get_character(inferior_id)
	if(!superior || !inferior)
		return
	// a sire is usually the regnant too, so the sire and childe icons are enough
	if(kind == BLOOD_BOND_REGNANT && SSblood_bonds.get_bond(BLOOD_BOND_EMBRACE, superior_id, inferior_id))
		return
	var/datum/mind/superior_mind = SSblood_bonds.get_character_mind(superior_id)
	var/datum/mind/inferior_mind = SSblood_bonds.get_character_mind(inferior_id)
	switch(kind)
		if(BLOOD_BOND_EMBRACE)
			add_hud(superior, inferior_mind, "sire")
			add_hud(inferior, superior_mind, "childe")
		if(BLOOD_BOND_VAULDERIE)
			add_hud(superior, inferior_mind, get_pack_state(superior_mind), 'modular_darkpack/modules/jobs/icons/sabbat.dmi')
			add_hud(inferior, superior_mind, get_pack_state(inferior_mind), 'modular_darkpack/modules/jobs/icons/sabbat.dmi')
		else
			add_hud(superior, inferior_mind, "regnant_[level]")
			add_hud(inferior, superior_mind, "thrall_[level]")

/// matches the sabbat hud so this doesnt cover up a ductus or priest icon
/datum/blood_bond/proc/get_pack_state(datum/mind/target_mind)
	var/datum/antagonist/sabbatist/membership = target_mind?.has_antag_datum(/datum/antagonist/sabbatist)
	return membership?.antag_hud_name || "pack"

/datum/blood_bond/proc/add_hud(mob/living/target, datum/mind/viewer, hud_state, hud_icon = 'modular_darkpack/modules/blood_bonds/icons/blood_bond_hud.dmi')
	if(!viewer)
		return
	var/image/hud_image = image(hud_icon, target, hud_state)
	SET_PLANE_EXPLICIT(hud_image, ABOVE_GAME_PLANE, target)
	var/datum/hud = target.add_alt_appearance(/datum/atom_hud/alternate_appearance/basic/blood_bond, "blood_bond_[REF(src)]", hud_image, NONE, viewer)
	if(hud)
		LAZYADD(huds, WEAKREF(hud))

/// text the viewer gets for examining the other side of this
/datum/blood_bond/proc/get_examine_text(mob/living/target, viewer_id)
	if(kind == BLOOD_BOND_EMBRACE)
		if(viewer_id == inferior_id)
			return "[target.p_They()] [target.p_are()] your sire."
		return "[target.p_They()] [target.p_are()] your childe."
	if(kind == BLOOD_BOND_VAULDERIE)
		if(viewer_id == inferior_id)
			switch(level)
				if(1)
					return "You drank [target.p_their()] blood in the Vaulderie. You feel some loyalty to [target.p_them()]."
				if(2)
					return "You drank [target.p_their()] blood in the Vaulderie. You trust [target.p_them()] with your unlife."
			return "You're bound to [target.p_them()] by the Vaulderie. You'd die for [target.p_them()]."
		switch(level)
			if(1)
				return "[target.p_They()] drank your blood in the Vaulderie. [target.p_They()] feel[target.p_s()] some loyalty to you."
			if(2)
				return "[target.p_They()] drank your blood in the Vaulderie. [target.p_They()] trust[target.p_s()] you with [target.p_their()] unlife."
		return "[target.p_They()] [target.p_are()] bound to you by the Vaulderie. [target.p_They()] would die for you."
	if(viewer_id == inferior_id)
		switch(level)
			if(1)
				return "You've had [target.p_their()] blood. You like having [target.p_them()] around."
			if(2)
				return "You've had [target.p_their()] blood, and you want more. It's hard to tell [target.p_them()] no."
		return "You're bound to [target.p_them()]. You'd do almost anything [target.p_they()] asked."
	switch(level)
		if(1)
			return "[target.p_They()] [target.p_have()] had your blood. [target.p_They()] seem[target.p_s()] to like you."
		if(2)
			return "[target.p_They()] [target.p_have()] had your blood, and it's taken hold. [target.p_They()] want[target.p_s()] your approval."
	return "[target.p_They()] [target.p_are()] bound to you."

/// only shown to one mind, no matter which mob theyre in
/datum/atom_hud/alternate_appearance/basic/blood_bond
	var/datum/weakref/viewer_ref

/datum/atom_hud/alternate_appearance/basic/blood_bond/New(key, image/I, options, datum/mind/viewer)
	viewer_ref = WEAKREF(viewer)
	return ..(key, I, options)

/datum/atom_hud/alternate_appearance/basic/blood_bond/mobShouldSee(mob/M)
	return isliving(M) && M.mind && IS_WEAKREF_OF(M.mind, viewer_ref)
