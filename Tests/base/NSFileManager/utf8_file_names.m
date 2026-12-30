/* NextBSD: with GNUSTEP_STRING_ENCODING unset, the default C string
   encoding is UTF-8 whatever the locale, so file names are UTF-8 on disk
   (nextbsd/nextbsd#1148).  Under the C locale it used to be ISO Latin-1,
   which garbled every non-Latin file name.

   The encoding is worked out once per process, possibly before main(), so
   each case runs in a child started with the environment it needs. */
#import "Testing.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/NSException.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSString.h>

#include <dirent.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

/* 日本語.txt */
static const char	jaName[] =
  "\xe6\x97\xa5\xe6\x9c\xac\xe8\xaa\x9e.txt";

/* Run this test again with MODE, LC_ALL=C and GNUSTEP_STRING_ENCODING
   set to ENC, or unset when ENC is NULL.  Returns its exit status. */
static int
runChild(char **argv, const char *mode, const char *enc)
{
  pid_t	pid;
  int	status;

  fflush(stdout);
  fflush(stderr);
  pid = fork();
  if (pid == 0)
    {
      setenv("GS_UTF8_FILE_NAMES_MODE", mode, 1);
      setenv("LC_ALL", "C", 1);
      if (enc != NULL)
	setenv("GNUSTEP_STRING_ENCODING", enc, 1);
      else
	unsetenv("GNUSTEP_STRING_ENCODING");
      execv(argv[0], argv);
      _exit(127);
    }
  if (pid < 0 || waitpid(pid, &status, 0) != pid)
    return -1;
  return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static void
testUTF8(void)
{
  NSFileManager	*fm = [NSFileManager defaultManager];
  NSString	*name = [NSString stringWithUTF8String: jaName];
  NSString	*dir;
  NSString	*path;
  NSArray	*list;
  const char	*fsr;
  char		bad[1024];
  DIR		*d;
  struct dirent	*de;
  BOOL		onDisk = NO;
  int		fd;

  PASS([NSString defaultCStringEncoding] == NSUTF8StringEncoding,
    "with no GNUSTEP_STRING_ENCODING the default is UTF-8 under LC_ALL=C");

  fsr = [name fileSystemRepresentation];
  PASS(fsr != NULL && strcmp(fsr, jaName) == 0,
    "-fileSystemRepresentation of a Japanese name is its UTF-8 bytes");

  dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"utf8_file_names.%d", (int)getpid()]];
  PASS([fm createDirectoryAtPath: dir
     withIntermediateDirectories: YES
		      attributes: nil
			   error: NULL],
    "a scratch directory can be made");

  path = [dir stringByAppendingPathComponent: name];
  PASS([fm createFileAtPath: path contents: nil attributes: nil],
    "NSFileManager creates a file with a Japanese name");
  list = [fm contentsOfDirectoryAtPath: dir error: NULL];
  PASS_EQUAL(list, [NSArray arrayWithObject: name],
    "-contentsOfDirectoryAtPath: gives the same name back");

  if ((d = opendir([dir fileSystemRepresentation])) != NULL)
    {
      while ((de = readdir(d)) != NULL)
	if (strcmp(de->d_name, jaName) == 0)
	  onDisk = YES;
      closedir(d);
    }
  PASS(onDisk, "the name on disk is the UTF-8 bytes");
  unlink([path fileSystemRepresentation]);

  /* A name that isn't valid UTF-8 (a Latin-1 é): Latin-1 could decode any
     byte, UTF-8 can't.  The directory must still list. */
  snprintf(bad, sizeof(bad), "%s/caf\xe9", [dir fileSystemRepresentation]);
  fd = open(bad, O_CREAT | O_WRONLY, 0644);
  PASS(fd >= 0, "a file named with the raw byte 0xE9 can be made");
  if (fd >= 0)
    close(fd);
  list = nil;
  NS_DURING
    list = [fm contentsOfDirectoryAtPath: dir error: NULL];
  NS_HANDLER
    list = nil;
  NS_ENDHANDLER
  PASS(list != nil,
    "a directory holding a name that isn't UTF-8 still lists");
  printf("# a name that isn't UTF-8 lists as: %s\n",
    [[list description] UTF8String]);
  unlink(bad);

  rmdir([dir fileSystemRepresentation]);
}

static void
testOverride(void)
{
  PASS([NSString defaultCStringEncoding] == NSISOLatin1StringEncoding,
    "GNUSTEP_STRING_ENCODING=NSISOLatin1StringEncoding still overrides it");
}

int
main(int argc, char **argv)
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  const char		*mode = getenv("GS_UTF8_FILE_NAMES_MODE");

  if (mode != NULL && strcmp(mode, "utf8") == 0)
    {
      testUTF8();
    }
  else if (mode != NULL && strcmp(mode, "override") == 0)
    {
      testOverride();
    }
  else
    {
      START_SET("UTF-8 file names by default")
      PASS(strchr(argv[0], '/') != NULL
	&& runChild(argv, "utf8", NULL) == 0,
	"the UTF-8 checks ran to the end");
      PASS(strchr(argv[0], '/') != NULL
	&& runChild(argv, "override", "NSISOLatin1StringEncoding") == 0,
	"the override check ran to the end");
      END_SET("UTF-8 file names by default")
    }
  [arp release];
  return 0;
}
