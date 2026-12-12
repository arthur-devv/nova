#include <KIO/ThumbnailCreator>
#include <KPluginFactory>
#include <QImage>
#include <QProcess>
#include <QTemporaryDir>
#include <QDir>
class FilesMediaThumbnail : public KIO::ThumbnailCreator {
 Q_OBJECT
public:
 FilesMediaThumbnail(QObject *parent, const QVariantList &args):KIO::ThumbnailCreator(parent,args){}
 KIO::ThumbnailResult create(const KIO::ThumbnailRequest &r) override {
  if(!r.url().isLocalFile())return KIO::ThumbnailResult::fail();
  const QString path=r.url().toLocalFile();
  const QString server=QDir::homePath()+"/Homeserver";
  // Never decode large files from the SSHFS mount just to draw a folder view.
  if(path==server || path.startsWith(server+"/"))return KIO::ThumbnailResult::fail();
  const int size=qBound(128,qMax(r.targetSize().width(),r.targetSize().height()),1024);
  QTemporaryDir dir; if(!dir.isValid())return KIO::ThumbnailResult::fail();
  const QString prefix=dir.path()+"/preview", output=prefix+".png";
  QProcess p; p.setStandardErrorFile(QProcess::nullDevice());p.setStandardOutputFile(QProcess::nullDevice());
  if(r.mimeType()=="application/pdf")p.start("/usr/bin/pdftoppm", {"-f","1","-singlefile","-scale-to",QString::number(size),"-png",path,prefix});
  else if(r.mimeType().startsWith("video/"))p.start("/usr/bin/ffmpeg",{"-v","error","-nostdin","-threads","1","-i",path,"-frames:v","1","-vf",QString("thumbnail=30,scale=%1:%1:force_original_aspect_ratio=decrease").arg(size),"-threads","1","-y",output});
  else return KIO::ThumbnailResult::fail();
  if(!p.waitForFinished(4000)){p.kill();p.waitForFinished(500);return KIO::ThumbnailResult::fail();}
  if(p.exitStatus()!=QProcess::NormalExit || p.exitCode()!=0)return KIO::ThumbnailResult::fail();
  QImage image(output);return image.isNull()?KIO::ThumbnailResult::fail():KIO::ThumbnailResult::pass(image);
 }
};
K_PLUGIN_CLASS_WITH_JSON(FilesMediaThumbnail,"filesmedia.json")
#include "filesmedia.moc"
