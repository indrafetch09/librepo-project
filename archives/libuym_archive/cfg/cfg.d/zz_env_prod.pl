######################################################################
#
#  Production secrets & site metadata overrides (loaded last via zz_).
#  Reads /opt/eprints3/cfg/prod_env.pl (written by entrypoint.sh when
#  EP_SECURE_HOST is set) so real production credentials stay in .env
#  and out of Git.
#
#  Local dev (http://localhost) is unaffected.
#
######################################################################

{
	my $prod_env = {};
	my $env_file = '/opt/eprints3/cfg/prod_env.pl';
	if ( -r $env_file )
	{
		my $loaded = do $env_file;
		$prod_env = $loaded if ref($loaded) eq 'HASH';
	}

	my $get = sub {
		my ($key) = @_;
		return $prod_env->{$key} if defined $prod_env->{$key} && length( $prod_env->{$key} );
		return $ENV{$key} if defined $ENV{$key} && length( $ENV{$key} );
		return undef;
	};

	if ( defined $get->('EP_SECURE_HOST') )
	{
		if ( defined( my $v = $get->('DB_HOST') ) )        { $c->{dbhost}          = $v; }
		if ( defined( my $v = $get->('EP_DB_NAME') ) )     { $c->{dbname}          = $v; }
		if ( defined( my $v = $get->('EP_DB_USER') ) )     { $c->{dbuser}          = $v; }
		if ( defined( my $v = $get->('EP_DB_PASS') ) )     { $c->{dbpass}          = $v; }
		if ( defined( my $v = $get->('EP_ADMIN_EMAIL') ) ) { $c->{adminemail}      = $v; }
		if ( defined( my $v = $get->('EP_CSRF_SALT') ) )   { $c->{csrf_token_salt} = $v; }

		my $oai_id = $get->('EP_OAI_ARCHIVE_ID') || $get->('EP_SECURE_HOST');
		if ( defined $oai_id && ref( $c->{oai} ) eq 'HASH' )
		{
			$c->{oai}->{v2}->{archive_id} = $oai_id;
		}
	}
}
