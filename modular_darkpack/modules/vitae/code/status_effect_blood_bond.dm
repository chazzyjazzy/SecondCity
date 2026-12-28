/datum/status_effect/blood_bond
	id = "circulation"
	duration = INFINITY
	status_type = STATUS_EFFECT_UNIQUE
	alert_type = /atom/movable/screen/alert/status_effect/blood_bond
	/// The Regnant of a Blood Bond, null unless Blood Bond made in round
	var/mob/living/regnant_name

/datum/status_effect/blood_bond/on_creation(mob/living/new_owner, mob/living/regnant)
	. = ..()
	if(.)
		linked_alert.desc = "You're in blood bond with [regnant.real_name]!"
		regnant_name = regnant
		RegisterSignal(regnant, COMSIG_QDELETING, PROC_REF(on_regnant_deleted))

/datum/status_effect/blood_bond/on_remove()
	. = ..()
	if(regnant_name)
		UnregisterSignal(regnant_name, COMSIG_QDELETING)
		regnant_name = null

/datum/status_effect/blood_bond/proc/on_regnant_deleted(datum/source)
	SIGNAL_HANDLER
	regnant_name = null

/atom/movable/screen/alert/status_effect/blood_bond
	name = "Blood Bond"
	desc = "You're in a blood bond!"
	icon_state = "blood_bond"
	icon = 'modular_darkpack/modules/vitae/icons/blood_bond.dmi'
