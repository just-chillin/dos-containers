/*

  HTTPSRV.CPP -- a minimal HTTP/1.0 server for PC-MOS/386, built against
  mTCP (https://github.com/mbbrutman/mTCP), running under QEMU's emulated
  NE2000 NIC via a crynwr-style packet driver.

  Structurally modeled on mTCP's own APPS/SAMPLE/SAMPLE.CPP listen path
  (the simplest real example of TcpSocketMgr's listen/accept loop in the
  mTCP tree) rather than APPS/FTPSRV, which is 4000+ lines of multi-client
  FTP protocol state machine -- far more complexity than an HTTP/1.0
  responder needs.

  Scope, deliberately: one request at a time, request line only (headers
  ignored), a single canned response for every request. No file serving,
  no keep-alive. See wiki/webserver.md for what a v2 would add.

*/

#include <dos.h>
#include <io.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

#include "types.h"
#include "trace.h"
#include "utils.h"
#include "packet.h"
#include "arp.h"
#include "udp.h"
#include "dns.h"
#include "tcp.h"
#include "tcpsockm.h"


#define HTTP_PORT      (80)
#define RECV_BUFFER_SIZE (1024)

static uint8_t recvBuffer[RECV_BUFFER_SIZE];

static const char ResponseBody[] =
  "<html><head><title>PC-MOS/386</title></head>\r\n"
  "<body style=\"font-family: monospace; background: black; color: #0f0;\">\r\n"
  "<h1>Hello from PC-MOS/386, rel 5.01 (1992)</h1>\r\n"
  "<p>Served by a C++ program built with Open Watcom, linked against mTCP,\r\n"
  "running on a virtual 486 under QEMU, on an Apple Silicon Mac, in 2026.</p>\r\n"
  "<p>The kernel that just handled this TCP connection was written when the\r\n"
  "web was two years old.</p>\r\n"
  "</body></html>\r\n";


// Ctrl-Break / Ctrl-C handling, same convention as every other mTCP app --
// once initStack hooks the timer interrupt, this is the only clean way out.
volatile uint8_t CtrlBreakDetected = 0;

void __interrupt __far ctrlBreakHandler( ) {
  CtrlBreakDetected = 1;
}

void __interrupt __far ctrlCHandler( ) {
  // Ctrl-C is a legal character over the wire; do nothing here.
}


static void shutdownStack( int rc ) {
  Utils::endStack( );
  Utils::dumpStats( stderr );
  exit( rc );
}


// Send a fixed HTTP/1.0 response. Blocking-ish: enqueues via send() and
// pumps the stack a few times to let it actually go out before we close --
// closing immediately after enqueueing risks the FIN beating the data out
// the door on a stack this simple.
static void sendResponse( TcpSocket *s ) {

  char header[128];
  int headerLen = sprintf( header,
    "HTTP/1.0 200 OK\r\n"
    "Content-Type: text/html\r\n"
    "Content-Length: %u\r\n"
    "Connection: close\r\n"
    "\r\n",
    (unsigned)(sizeof(ResponseBody) - 1) );

  s->send( (uint8_t *)header, headerLen );
  s->send( (uint8_t *)ResponseBody, sizeof(ResponseBody) - 1 );

  // Give the stack several trips through the loop to actually drain the
  // send queue before we close the socket out from under it.
  for ( uint16_t i = 0; i < 200; i++ ) {
    PACKET_PROCESS_SINGLE;
    Arp::driveArp( );
    Tcp::drivePackets( );
    if ( s->outgoing.entries == 0 && s->sent.entries == 0 ) break;
  }
}


// Pull whatever's arrived into recvBuffer and see if we have a full
// request line (ends in \n). We don't care about anything past it --
// headers are read and thrown away implicitly by just not looking for
// them; the client will get its response regardless of what else it sent.
static bool haveRequestLine( uint16_t len ) {
  for ( uint16_t i = 0; i < len; i++ ) {
    if ( recvBuffer[i] == '\n' ) return true;
  }
  return false;
}


int main( void ) {

  fprintf( stderr, "PC-MOS/386 HTTP server (mTCP) starting...\n\n" );

  if ( Utils::parseEnv( ) != 0 ) {
    fprintf( stderr, "Set MTCPCFG to point at httpsrv.cfg first.\n" );
    exit( -1 );
  }

  if ( Utils::initStack( 2, TCP_SOCKET_RING_SIZE, ctrlBreakHandler, ctrlCHandler ) ) {
    fprintf( stderr, "Failed to initialize TCP/IP - exiting\n" );
    exit( -1 );
  }

  // From here on, shutdownStack() is the only clean exit -- the timer
  // interrupt is hooked.

  TcpSocket *listeningSocket = TcpSocketMgr::getSocket( );
  listeningSocket->listen( HTTP_PORT, RECV_BUFFER_SIZE );

  fprintf( stderr, "Listening on port %u. Press Ctrl-Break to stop.\n\n", HTTP_PORT );

  while ( 1 ) {

    if ( CtrlBreakDetected ) break;

    PACKET_PROCESS_SINGLE;
    Arp::driveArp( );
    Tcp::drivePackets( );

    TcpSocket *client = TcpSocketMgr::accept( );
    if ( client == NULL ) continue;

    fprintf( stderr, "Connection from %d.%d.%d.%d:%u\n",
             client->dstHost[0], client->dstHost[1],
             client->dstHost[2], client->dstHost[3],
             client->dstPort );

    // Sequential handling: block this loop iteration's worth of time on
    // one client before accepting the next. Fine for a demo server; a
    // real one would track multiple TcpSocket* and service them all each
    // pass instead.
    uint16_t recvLen = 0;
    uint16_t spins = 0;
    while ( recvLen < RECV_BUFFER_SIZE && spins < 2000 ) {

      if ( CtrlBreakDetected ) break;

      PACKET_PROCESS_SINGLE;
      Arp::driveArp( );
      Tcp::drivePackets( );

      if ( client->isRemoteClosed( ) ) break;

      int16_t rc = client->recv( recvBuffer + recvLen, RECV_BUFFER_SIZE - recvLen );
      if ( rc > 0 ) {
        recvLen += rc;
        if ( haveRequestLine( recvLen ) ) break;
      }
      else if ( rc < 0 ) {
        break;
      }

      spins++;
    }

    if ( recvLen > 0 ) {
      sendResponse( client );
    }

    client->close( );
    TcpSocketMgr::freeSocket( client );
  }

  fprintf( stderr, "\nShutting down.\n" );

  listeningSocket->close( );
  TcpSocketMgr::freeSocket( listeningSocket );

  shutdownStack( 0 );
  return 0;
}
