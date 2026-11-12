######################################################################
#
#  Fields shown in the public record page (summary page) table.
#
#  The core list is in flavours/pub_lib/cfg.d/eprint_render.pl.  Setting
#  it here replaces that list; add or remove field names as needed.
#
######################################################################

$c->{summary_page_metadata} = [qw/
	keywords
	study_program
	advisor
	language
	id_number
	subjects
	divisions
	datestamp
	lastmod
/];
