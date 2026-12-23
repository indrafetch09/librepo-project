######################################################################
#
#  Production HTTPS host override (runs after 10_core.pl and before
#  20_baseurls.pl, misc.pl, and oai.pl so base_url, perl_url,
#  cookie_domain, and OAI URLs derive automatically).
#
#  Active only when EP_SECURE_HOST is set (docker-compose.prod.yml).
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

	my $securehost = $get->('EP_SECURE_HOST');
	if ( defined $securehost )
	{
		$c->{host} = undef;
		$c->{securehost} = $securehost;
		$c->{secureport} = $get->('EP_SECURE_PORT') || 443;
		$c->{https_root} = undef;
	}
}
