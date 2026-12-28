package no.stromberg.okart.app

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/** Setter den nye filen i stedet for den gamle, i ett. Som File.renameTo på Android, men den svarer nei på Windows når den gamle finnes, og da feiler prøvene på PC-en. */
@Throws(IOException::class)
internal fun bytt(ny: File, gammel: File) {
    Files.move(ny.toPath(), gammel.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
}
