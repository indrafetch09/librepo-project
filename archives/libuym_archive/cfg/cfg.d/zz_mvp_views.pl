######################################################################
#
#  Browse views for the public catalogue.
#
#  This replaces $c->{browse_views} from flavours/pub_lib/cfg.d/views.pl.
#  After changing it run:
#
#      make views
#
#  Each view becomes /view/<id>/ (and the matching "Browse by ..." link).
#  The field's browse_link property in cfg.d/zz_mvp_fields.pl must match
#  the view id, otherwise the links on the record page will 404.
#
######################################################################

$c->{browse_views} = [
	{
		id => "year",
		menus => [
			{
				fields => [ "date;res=year" ],
				reverse_order => 1,
				allow_null => 1,
				new_column_at => [10,10],
			}
		],
		order => "creators_name/title",
		variations => [
			"creators_name;first_letter",
			"type",
			"DEFAULT" ],
	},
	{
		id => "type",
		menus => [
			{
				fields => [ "type" ],
				hideempty => 1,
			}
		],
		order => "creators_name/title",
		include => 1,
		variations => [
			"creators_name;first_letter",
			"DEFAULT" ],
	},
	{
		id => "divisions",
		menus => [
			{
				fields => [ "divisions" ],
				hideempty => 1,
			},
			{
				fields => [ "date;res=year" ],
				reverse_order => 1,
				allow_null => 1,
				hideempty => 1,
			},
		],
		order => "creators_name/title",
		include => 1,
		variations => [
			"creators_name;first_letter",
			"type",
			"DEFAULT",
		],
	},
	{
		id => "study_programs",
		menus => [
			{
				fields => [ "study_program" ],
				hideempty => 1,
			},
			{
				fields => [ "date;res=year" ],
				reverse_order => 1,
				allow_null => 1,
				hideempty => 1,
			},
		],
		order => "creators_name/title",
		include => 1,
		variations => [
			"creators_name;first_letter",
			"type",
			"DEFAULT",
		],
	},
	{
		id => "subjects",
		menus => [
			{
				fields => [ "subjects" ],
				hideempty => 1,
			}
		],
		order => "creators_name/title",
		include => 1,
		variations => [
			"creators_name;first_letter",
			"type",
		],
	},
	{
		id => "creators",
		allow_null => 0,
		hideempty => 1,
		menus => [
			{
				fields => [ "creators_name" ],
				new_column_at => [1, 1],
				mode => "sections",
				open_first_section => 1,
				group_range_function => "EPrints::Update::Views::cluster_ranges_30",
				grouping_function => "EPrints::Update::Views::group_by_a_to_z",
			},
		],
		order => "-date/title",
		variations => [
			"type",
			"DEFAULT",
		],
	},
];
