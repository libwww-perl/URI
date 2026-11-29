package URI::urn;    # RFC 2141

use strict;
use warnings;

our $VERSION = '5.41';

use parent 'URI';

use Carp qw(carp);

# Cache of NID => implementing class.  It is emptied when full, and NIDs
# too long to name a module file are not kept, because the NID grammar
# admits an unlimited number of names of unlimited length.
my %implementor;
my $IMPLEMENTOR_MAX = 1000;

sub _init {
    my $class = shift;
    my $self  = $class->SUPER::_init(@_);
    my $nid   = $self->nid;

    my $impclass = $implementor{$nid};
    return $impclass->_urn_init($self, $nid) if $impclass;

    $impclass = "URI::urn";
    if ($nid =~ /^[A-Za-z\d][A-Za-z\d\-]*\z/) {
        my $id = $nid;

        # make it a legal perl identifier
        $id =~ s/-/_/g;
        $id = "_$id" if $id =~ /^\d/;

        my $try = "URI::urn::$id";
        $impclass = $try if URI::_load_implementor($try);
    }
    else {
        carp("Illegal namespace identifier '$nid' for URN '$self'") if $^W;
    }
    if (length($nid) <= 252) {
        %implementor = () if keys %implementor >= $IMPLEMENTOR_MAX;
        $implementor{$nid} = $impclass;
    }
    return $impclass->_urn_init($self, $nid);
}

sub _urn_init {
    my ($class, $self) = @_;
    bless $self, $class;
}

sub _nid {
    my $self   = shift;
    my $opaque = $self->opaque;
    if (@_) {
        my $v   = $opaque;
        my $new = shift;
        $v =~ s/[^:]*/$new/;
        $self->opaque($v);

        # XXX possible rebless
    }
    $opaque =~ s/:.*//s;
    return $opaque;
}

sub nid {    # namespace identifier
    my $self = shift;
    my $nid  = $self->_nid(@_);
    $nid = lc($nid) if defined($nid);
    return $nid;
}

sub nss {    # namespace specific string
    my $self   = shift;
    my $opaque = $self->opaque;
    if (@_) {
        my $v   = $opaque;
        my $new = shift;
        if (defined $new) {
            $v =~ s/(:|\z).*/:$new/;
        }
        else {
            $v =~ s/:.*//s;
        }
        $self->opaque($v);
    }
    return undef unless $opaque =~ s/^[^:]*://;
    return $opaque;
}

sub canonical {
    my $self = shift;
    my $nid  = $self->_nid;
    my $new  = $self->SUPER::canonical;
    return $new        if $nid !~ /[A-Z]/ || $nid =~ /%/;
    $new = $new->clone if $new == $self;
    $new->nid(lc($nid));
    return $new;
}

1;
