provider "aws" {
  region = "eu-north-1"
}

resource "aws_db_instance" "example" {
   identifier              = "mydbinstance"
   allocated_storage       = 20
   engine                  = "mysql"
   instance_class          = "db.t3.micro"
   db_name                 = "mydb"
   username                = "admin"
   password                = var.db_password


   skip_final_snapshot = false
   final_snapshot_identifier = "mydbinstance-final-snapshot-20261208"
}