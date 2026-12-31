######################################################################
#
#  Metadata for the institutional repository (MVP).
#
#  This file is loaded after the pub flavour, so it can add fields to
#  the eprint dataset.  After changing this file run:
#
#      make update     # add the new database columns
#      make reload
#
#  The label shown to users lives in cfg/lang/en/phrases/local.xml
#  (eprint_fieldname_<field>).
#
######################################################################

push @{$c->{fields}->{eprint}},

# Faculty / unit.  The faculty field itself is the standard EPrints
# "divisions" field (defined in the pub flavour); its tree lives in
# cfg/subjects under the top-level subject "divisions".  Keeping that
# name means the existing /view/divisions/ browse page and the theme
# navigation keep working.
#
# Study programme (program studi).  Single-valued because a thesis
# belongs to one programme.
{
	name => 'study_program',
	type => 'subject',
	top => 'study_programs',
	browse_link => 'study_programs',
},

# Supervisors / advisors (pembimbing).  Same shape as creators so names
# render and export consistently.
{
	name => 'advisor',
	type => 'compound',
	multiple => 1,
	fields => [
		{
			sub_name => 'name',
			type => 'name',
			hide_honourific => 1,
			hide_lineage => 1,
			family_first => 1,
		},
		{
			sub_name => 'id',
			type => 'text',
			input_cols => 20,
			allow_null => 1,
			export_as_xml => 0,
		},
	],
	input_boxes => 2,
},

# Language of the work itself (the document-level language field is
# separate and describes the file).  Values come from lib/namedsets/languages.
{
	name => 'language',
	type => 'namedset',
	set_name => 'languages',
},

;

# Tailor thesis_type options for UYM study levels (D3, S1, Profesi, S2, S3).
for my $field ( @{$c->{fields}->{eprint}} )
{
	if ( $field->{name} eq 'thesis_type' )
	{
		$field->{options} = [qw(
			diploma
			bachelor
			profesi
			other
		)];
		last;
	}
}
