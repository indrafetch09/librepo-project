######################################################################
#
#  Hide internal user.preference (storable) raw Perl Data::Dumper
#  output from the User Profile HTML view (Screen::Workflow::View).
#  Screen::Items and Screen::Review still read/write preferences as normal.
#
######################################################################

push @{$c->{fields}->{user}},
{
	name => "preference",
	type => "storable",
	sql_index => 0,
	text_index => 0,
	volatile => 1,
	show_in_html => 0,
	replace_core => 1,
};
