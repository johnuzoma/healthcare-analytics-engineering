{% docs jny_id %}
Journey key. A hash of the patient's journey number and patient id, shared by every encounter and event in the journey.
{% enddocs %}

{% docs jny_seq_no %}
The patient's nth journey, in time order. Repeats across patients, so use jny_id as the key.
{% enddocs %}

{% docs patient_id %}
Patient the record belongs to.
{% enddocs %}

{% docs jny_start_date %}
Start date of the first recorded encounter. NULL when treatment is dated before the first recorded encounter, which signals a missing encounter.
{% enddocs %}

{% docs jny_end_date %}
End date of the journey's last-ending encounter.
{% enddocs %}

{% docs entry_point %}
Encounter class of the journey's first encounter (for example Emergency or Wellness).
{% enddocs %}

{% docs path_signature %}
Encounter classes in time order, joined by ' > ' (for example Wellness > Ambulatory > Ambulatory).
{% enddocs %}

{% docs primary_diagnosis %}
Name of the journey's primary condition, or 'No diagnosis' when it has no Clinical or Physiological condition.
{% enddocs %}

{% docs enc_id %}
Encounter the event belongs to. Repeats across the events of one encounter.
{% enddocs %}

{% docs event_type %}
Kind of event: the encounter class for encounter rows; Procedure, Imaging Study, Immunization, Observation, Medication or Careplan for child records; the allergy type for allergies; and for conditions the course or category plus ' Condition', or Historical Record.
{% enddocs %}

{% docs event_sort %}
Order for events that share a date: encounter classes 1-6, then allergy, observation, condition, imaging, procedure, immunization, medication, careplan (7-14).
{% enddocs %}

{% docs is_encounter %}
1 for encounter rows, 0 for child events.
{% enddocs %}